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
        paths::applications_dir(home).join("cyan1de-processes.desktop"),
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

#[derive(Clone, Copy, PartialEq, Eq)]
enum LegacyAutostart {
    Topbar,
    Welcome,
    Lockscreen,
    RetiredApp,
    Polkit,
}

fn classify_legacy_qs_command(command: &str) -> Option<LegacyAutostart> {
    // Both shipped before cyan1de had its own prompt.
    if command == "command -v hyprpolkitagent >/dev/null 2>&1 && hyprpolkitagent"
        || command == "systemctl --user start hyprpolkitagent"
    {
        return Some(LegacyAutostart::Polkit);
    }
    let mut tokens = command.split_whitespace();
    let mut program = tokens.next()?;
    if program == "env" {
        loop {
            let token = tokens.next()?;
            if token.contains('=') {
                continue;
            }
            program = token;
            break;
        }
    }
    if program != "qs" || tokens.next()? != "-c" {
        return None;
    }
    let config = tokens.next()?;
    if tokens.any(|arg| arg != "-d" && arg != "-n") {
        return None;
    }
    match config {
        "topbar" => Some(LegacyAutostart::Topbar),
        "welcome" => Some(LegacyAutostart::Welcome),
        "lockscreen" => Some(LegacyAutostart::Lockscreen),
        "osd" | "launcher" | "emoji" | "background" | "settings" | "notifications" => {
            Some(LegacyAutostart::RetiredApp)
        }
        _ => None,
    }
}

fn exec_cmd_body(line: &str) -> Option<&str> {
    line.trim()
        .strip_prefix("hl.exec_cmd(\"")?
        .strip_suffix("\")")
}

fn replace_exec_cmd(line: &str, command: &str) -> String {
    let indent = &line[..line.len() - line.trim_start().len()];
    format!("{indent}hl.exec_cmd(\"{command}\")")
}

/// Remove Quickshell app daemons from older autostart.lua files and move the
/// topbar/welcome/lockscreen entries to their current wrappers. Older cyan1de
/// releases launched osd, launcher, emoji, background, settings, notifications
/// and welcome on every Hyprland start; upgrades preserve ~/.config/hypr, so
/// repair must migrate those legacy entries instead of leaving every app open.
pub(crate) fn migrate_legacy_autostart(home: &Path) -> Result<bool> {
    const TOPBAR: &str = "~/.config/quickshell/shared/qs-run.sh -c topbar -d";
    const WELCOME: &str = "~/.config/quickshell/welcome/autostart.sh";
    const LOCKSCREEN: &str = "~/.config/quickshell/lockscreen/lock.sh";

    let path = paths::hypr_dir(home).join("hyprland/autostart.lua");
    let Ok(text) = fs::read_to_string(&path) else {
        return Ok(false);
    };

    let mut have_topbar = false;
    let mut have_welcome = false;
    let mut have_lockscreen = false;
    for command in text.lines().filter_map(exec_cmd_body) {
        match command {
            TOPBAR => have_topbar = true,
            WELCOME => have_welcome = true,
            LOCKSCREEN => have_lockscreen = true,
            _ => {}
        }
    }

    let mut changed = false;
    let mut lines = Vec::new();
    for line in text.lines() {
        if let Some(kind) = exec_cmd_body(line).and_then(classify_legacy_qs_command) {
            changed = true;
            let (command, present) = match kind {
                LegacyAutostart::Topbar => (TOPBAR, &mut have_topbar),
                LegacyAutostart::Welcome => (WELCOME, &mut have_welcome),
                LegacyAutostart::Lockscreen => (LOCKSCREEN, &mut have_lockscreen),
                LegacyAutostart::RetiredApp => {
                    continue;
                }
                LegacyAutostart::Polkit => {
                    lines.push(replace_exec_cmd(line, "~/.config/quickshell/polkit/start.sh"));
                    continue;
                }
            };
            if *present {
                continue;
            }
            *present = true;
            lines.push(replace_exec_cmd(line, command));
            continue;
        }
        lines.push(line.to_string());
    }

    if !changed {
        return Ok(false);
    }

    let mut updated = lines.join("\n");
    if text.ends_with('\n') {
        updated.push('\n');
    }
    fs::write(&path, updated).with_context(|| format!("unable to update {}", path.display()))?;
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
        if migrate_legacy_autostart(home)? {
            ui::ok("Removed legacy cyan1de app launches from Hyprland autostart");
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

#[cfg(test)]
mod tests {
    use super::*;
    use std::time::{SystemTime, UNIX_EPOCH};

    fn temp_home(label: &str) -> PathBuf {
        let stamp = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap()
            .as_nanos();
        let dir = std::env::temp_dir().join(format!(
            "cyanctl-install-test-{label}-{}-{stamp}",
            std::process::id()
        ));
        fs::create_dir_all(&dir).unwrap();
        dir
    }

    fn write_autostart(home: &Path, text: &str) -> PathBuf {
        let path = home.join(".config/hypr/hyprland/autostart.lua");
        fs::create_dir_all(path.parent().unwrap()).unwrap();
        fs::write(&path, text).unwrap();
        path
    }

    #[test]
    fn migrates_broken_polkit_agent_line() {
        let home = temp_home("polkit-autostart");
        let path = write_autostart(
            &home,
            "    hl.exec_cmd(\"command -v hyprpolkitagent >/dev/null 2>&1 && hyprpolkitagent\")\n",
        );
        assert!(migrate_legacy_autostart(&home).unwrap());
        assert_eq!(
            fs::read_to_string(&path).unwrap(),
            "    hl.exec_cmd(\"~/.config/quickshell/polkit/start.sh\")\n"
        );
        fs::remove_dir_all(&home).unwrap();
    }

    #[test]
    fn migrates_legacy_quickshell_autostart_apps() {
        let home = temp_home("legacy-autostart");
        let path = write_autostart(
            &home,
            "hl.on(\"hyprland.start\", function ()\n\
             \x20   hl.exec_cmd(\"env QSG_RENDER_LOOP=threaded qs -c topbar -d\")\n\
             \x20   hl.exec_cmd(\"env QSG_RENDER_LOOP=threaded qs -c osd -d\")\n\
             \x20   hl.exec_cmd(\"env QSG_RENDER_LOOP=threaded qs -c launcher -d\")\n\
             \x20   hl.exec_cmd(\"env QSG_RENDER_LOOP=threaded qs -c emoji -d\")\n\
             \x20   hl.exec_cmd(\"env QSG_RENDER_LOOP=threaded qs -c background -d\")\n\
             \x20   hl.exec_cmd(\"env QSG_RENDER_LOOP=threaded qs -c settings -d\")\n\
             \x20   hl.exec_cmd(\"env QSG_RENDER_LOOP=threaded qs -c notifications -d\")\n\
             \x20   hl.exec_cmd(\"env QSG_RENDER_LOOP=threaded qs -c welcome -d\")\n\
             \x20   hl.exec_cmd(\"~/.config/quickshell/lockscreen/lock.sh\")\n\
             \x20   hl.exec_cmd(\"discord\")\n\
             \x20   hl.exec_cmd(\"~/.config/quickshell/calculator/toggle.sh\")\n\
             end)\n",
        );

        assert!(migrate_legacy_autostart(&home).unwrap());
        let updated = fs::read_to_string(&path).unwrap();
        assert!(updated.contains("~/.config/quickshell/shared/qs-run.sh -c topbar -d"));
        assert!(updated.contains("~/.config/quickshell/welcome/autostart.sh"));
        assert!(updated.contains("~/.config/quickshell/lockscreen/lock.sh"));
        assert!(updated.contains("hl.exec_cmd(\"discord\")"));
        assert!(updated.contains("hl.exec_cmd(\"~/.config/quickshell/calculator/toggle.sh\")"));
        for retired in [
            "osd",
            "launcher",
            "emoji",
            "background",
            "settings",
            "notifications",
        ] {
            assert!(!updated.contains(&format!("qs -c {retired}")));
        }
        assert!(!updated.contains("qs -c welcome"));
        assert!(!updated.contains("qs -c topbar"));
        assert!(updated.ends_with("end)\n"));
        assert_eq!(updated.matches("qs-run.sh -c topbar -d").count(), 1);

        assert!(!migrate_legacy_autostart(&home).unwrap());
        assert_eq!(fs::read_to_string(&path).unwrap(), updated);
        fs::remove_dir_all(&home).unwrap();
    }

    #[test]
    fn legacy_autostart_does_not_drop_duplicate_current_entries() {
        let home = temp_home("legacy-dedup");
        let path = write_autostart(
            &home,
            "hl.on(\"hyprland.start\", function ()\n\
             \x20   hl.exec_cmd(\"~/.config/quickshell/shared/qs-run.sh -c topbar -d\")\n\
             \x20   hl.exec_cmd(\"qs -c topbar -d\")\n\
             \x20   hl.exec_cmd(\"qs -c osd -d\")\n\
             \x20   hl.exec_cmd(\"qs -c emoji -n -d\")\n\
             end)",
        );

        assert!(migrate_legacy_autostart(&home).unwrap());
        let updated = fs::read_to_string(&path).unwrap();
        assert_eq!(updated.matches("qs-run.sh -c topbar -d").count(), 1);
        assert!(!updated.contains("qs -c osd"));
        assert!(!updated.contains("qs -c emoji"));
        assert!(!updated.ends_with('\n'));
        fs::remove_dir_all(&home).unwrap();
    }
}
