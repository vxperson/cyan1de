use std::fs;
use std::path::{Path, PathBuf};

use anyhow::{bail, Context, Result};
use chrono::Local;

use crate::assets::{self, RepairReport};
use crate::packages;
use crate::paths;
use crate::ui;

fn backup_existing(target: &Path) -> Result<Option<PathBuf>> {
    if !paths::path_exists(target) {
        return Ok(None);
    }
    let stamp = Local::now().format("%Y%m%d%H%M%S");
    let mut backup = PathBuf::from(format!("{}.bak.{stamp}", target.display()));
    let mut suffix = 1usize;
    while paths::path_exists(&backup) {
        backup = PathBuf::from(format!("{}.bak.{stamp}-{suffix}", target.display()));
        suffix += 1;
    }
    fs::rename(target, &backup)
        .with_context(|| format!("unable to back up {}", target.display()))?;
    Ok(Some(backup))
}

pub struct InstallOptions {
    pub install_packages: bool,
    pub no_packages: bool,
    pub yes: bool,
    pub commit: Option<String>,
}

pub fn install(home: &Path, options: &InstallOptions) -> Result<()> {
    ui::heading("Install cyan1de");

    // Fetch and extract the requested commit before changing packages or
    // backing up existing dotfiles, so a bad ID or network error is harmless.
    let commit_source = match options.commit.as_deref() {
        Some(commit) => {
            ui::note(&format!("Using configuration from commit {commit}"));
            Some(crate::commit::fetch_commit(commit)?)
        }
        None => None,
    };

    let install_packages = if options.install_packages {
        true
    } else if options.no_packages {
        false
    } else if options.yes {
        true
    } else if ui::stdin_is_terminal() {
        ui::prompt_yes_no("Install required packages with pacman?", true)?
    } else {
        ui::note("Non-interactive session: skipping packages (use --packages to install them).");
        false
    };

    if install_packages {
        ui::heading("Packages");
        ui::note(&format!(
            "Installing {} packages with pacman...",
            packages::PACKAGES.len()
        ));
        packages::install_required_packages()?;
        ui::ok("Packages are up to date");
        ui::heading("Services");
        ui::note("Enabling session, fingerprint, Bluetooth and power-profiles (best effort)...");
        packages::enable_services();
    } else {
        ui::note("Skipping package installation.");
    }

    let hypr = paths::hypr_dir(home);
    let quickshell = paths::quickshell_dir(home);
    if let Some(backup) = backup_existing(&hypr)? {
        ui::ok(&format!(
            "Backed up {} -> {}",
            hypr.display(),
            backup.display()
        ));
    }
    if let Some(backup) = backup_existing(&quickshell)? {
        ui::ok(&format!(
            "Backed up {} -> {}",
            quickshell.display(),
            backup.display()
        ));
    }

    ui::heading("Configuration");
    fs::create_dir_all(paths::config_dir(home))?;
    if let Some(source) = &commit_source {
        let count = assets::install_config_tree(home, source.config_root())?;
        ui::ok(&format!(
            "Installed {count} configuration entries from commit {}",
            source.commit
        ));
    } else {
        let count = assets::install_assets(home)?;
        ui::ok(&format!("Installed {count} configuration entries"));
    }
    packages::refresh_font_cache();

    ui::heading("Default applications");
    packages::set_mime_defaults(home);

    ui::heading("Done");
    ui::ok("cyan1de is installed");
    if let Some(source) = &commit_source {
        ui::note(&format!(
            "Installed configuration from commit {}; user files were backed up first.",
            source.commit
        ));
        ui::note("Run `cyanctl repair` to restore this package's embedded configuration later.");
    }
    ui::note("Reload Hyprland or log out and back in.");
    Ok(())
}

pub struct RemoveOptions {
    pub remove_packages: bool,
    pub no_packages: bool,
    pub yes: bool,
    pub dry_run: bool,
}

pub fn remove(home: &Path, options: &RemoveOptions) -> Result<()> {
    if !options.dry_run {
        if !options.yes {
            if !ui::stdin_is_terminal() {
                bail!("refusing to remove dotfiles without --yes in a non-interactive session");
            }
            let confirmed = ui::prompt_yes_no(
                "Remove the installed cyan1de dotfiles from ~/.config/hypr and ~/.config/quickshell?",
                false,
            )?;
            if !confirmed {
                ui::note("Cancelled.");
                return Ok(());
            }
        }
    }

    let remove_packages = if options.remove_packages {
        true
    } else if options.no_packages || options.dry_run {
        false
    } else if ui::stdin_is_terminal() {
        match packages::installed_cyan1de_packages() {
            Ok(installed) if installed.is_empty() => {
                ui::note("No cyan1de packages are installed.");
                false
            }
            Ok(installed) => {
                ui::note(&format!(
                    "Installed cyan1de packages: {}",
                    installed.join(", ")
                ));
                ui::prompt_yes_no(
                    "Also remove these packages with pacman -Rns? Shared system packages may be removed.",
                    false,
                )?
            }
            Err(error) => {
                ui::warn(&format!("Could not query installed packages: {error}"));
                false
            }
        }
    } else {
        false
    };

    let targets = [
        paths::hypr_dir(home),
        paths::quickshell_dir(home),
        paths::applications_dir(home).join("cyan1de-store.desktop"),
    ];

    ui::heading("Remove cyan1de");
    if options.dry_run {
        for target in &targets {
            if paths::path_exists(target) {
                ui::note(&format!("Would remove {}", target.display()));
            }
        }
        if remove_packages {
            match packages::installed_cyan1de_packages() {
                Ok(installed) if !installed.is_empty() => {
                    ui::note(&format!(
                        "Would remove packages with pacman -Rns: {}",
                        installed.join(", ")
                    ));
                }
                _ => ui::note("No cyan1de packages would be removed."),
            }
        }
        return Ok(());
    }

    for target in &targets {
        if !paths::path_exists(target) {
            ui::note(&format!("Already absent: {}", target.display()));
            continue;
        }
        if let Ok(metadata) = fs::symlink_metadata(target) {
            if metadata.is_dir() && !metadata.file_type().is_symlink() {
                fs::remove_dir_all(target)?;
            } else {
                fs::remove_file(target)?;
            }
        }
        ui::ok(&format!("Removed {}", target.display()));
    }

    if remove_packages {
        ui::heading("Packages");
        let removed = packages::remove_installed_packages()?;
        if removed.is_empty() {
            ui::note("None of the cyan1de packages are currently installed.");
        } else {
            ui::ok(&format!(
                "Removed {} package{}",
                removed.len(),
                if removed.len() == 1 { "" } else { "s" }
            ));
        }
    }

    ui::heading("Done");
    ui::ok("cyan1de dotfiles were removed");
    Ok(())
}

fn migrate_topbar_autostart(home: &Path) -> Result<bool> {
    let path = paths::hypr_dir(home).join("hyprland/autostart.lua");
    let Ok(text) = fs::read_to_string(&path) else {
        return Ok(false);
    };
    let old = "env QSG_RENDER_LOOP=threaded qs -c topbar -d";
    if !text.contains(old) {
        return Ok(false);
    }
    let updated = text.replacen(
        old,
        "~/.config/quickshell/shared/qs-run.sh -c topbar -d",
        1,
    );
    fs::write(&path, updated)
        .with_context(|| format!("unable to update {}", path.display()))?;
    Ok(true)
}

pub fn repair(home: &Path, dry_run: bool, no_packages: bool) -> Result<RepairReport> {
    let quickshell_exists = paths::quickshell_dir(home).exists();
    let hypr_exists = paths::hypr_dir(home).exists();
    if !quickshell_exists && !hypr_exists {
        bail!("cyan1de is not installed; run `cyanctl install` first");
    }

    let report = assets::repair_installation(home, dry_run)?;
    ui::heading(if dry_run {
        "Repair check"
    } else {
        "Repair cyan1de"
    });
    ui::note(&format!(
        "Checked {} embedded installation entries; {} preserved user settings file{} were left untouched.",
        report.checked,
        report.preserved_settings,
        if report.preserved_settings == 1 { "" } else { "s" }
    ));
    if !report.repaired_paths.is_empty() {
        for path in &report.repaired_paths {
            if dry_run {
                ui::note(&format!("Would restore {path}"));
            } else {
                ui::ok(&format!("Restored {path}"));
            }
        }
    }
    if report.permissions_fixed > 0 {
        if dry_run {
            ui::note(&format!(
                "Would make {} helper script{} executable",
                report.permissions_fixed,
                if report.permissions_fixed == 1 {
                    "s"
                } else {
                    ""
                }
            ));
        } else {
            ui::ok(&format!(
                "Made {} helper script{} executable",
                report.permissions_fixed,
                if report.permissions_fixed == 1 {
                    "s"
                } else {
                    ""
                }
            ));
        }
    }
    if report.repaired == 0 && report.permissions_fixed == 0 {
        ui::ok("Installation is healthy; nothing needed repair.");
    } else if !dry_run {
        ui::ok(&format!(
            "Repaired {} installation entr{}",
            report.repaired,
            if report.repaired == 1 { "y" } else { "ies" }
        ));
    }

    if !dry_run {
        packages::refresh_font_cache();
        if migrate_topbar_autostart(home)? {
            ui::ok("Updated topbar autostart to the low-memory launcher");
        }
        ui::heading("Default applications");
        packages::set_mime_defaults(home);
    }

    if !no_packages {
        let missing = packages::missing_shell_runtime_packages()?;
        if !missing.is_empty() {
            let install_list = packages::shell_runtime_install_list(&missing);
            ui::heading("Dependencies");
            ui::note(&format!(
                "Missing Quickshell runtime packages: {}",
                missing.join(", ")
            ));
            if dry_run {
                ui::note(&format!(
                    "Would install with pacman: {}",
                    install_list.join(", ")
                ));
            } else {
                ui::note(&format!(
                    "Installing {} with pacman...",
                    install_list.join(", ")
                ));
                packages::install_shell_runtime_packages(&missing)?;
                ui::ok("Quickshell sound dependencies are installed");
            }
        }
    }

    Ok(report)
}
