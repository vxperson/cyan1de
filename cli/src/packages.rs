use std::collections::HashSet;
use std::env;
use std::path::Path;
use std::process::{Command, Stdio};

use anyhow::{anyhow, bail, Result};

pub const PACKAGES: &[&str] = &[
    "hyprland",
    "quickshell",
    "qt6-multimedia",
    "qt6-multimedia-ffmpeg",
    "alacritty",
    "firefox",
    "xdg-desktop-portal-hyprland",
    "xdg-desktop-portal-gtk",
    "hyprpolkitagent",
    "pavucontrol",
    "brightnessctl",
    "ddcutil",
    "hyprsunset",
    "hypridle",
    "playerctl",
    "power-profiles-daemon",
    "fprintd",
    "bluez",
    "bluez-utils",
    "networkmanager",
    "pipewire",
    "wireplumber",
    "qt6ct",
    "adw-gtk-theme",
    "ttf-jetbrains-mono-nerd",
    "noto-fonts-emoji",
    "python",
    "fontconfig",
    "udisks2",
    "libnotify",
    "xdg-utils",
    "ripgrep",
    "wl-clipboard",
    "hyprpicker",
    "wf-recorder",
    "ffmpeg",
    "pipewire-pulse",
    "flatpak",
    "base-devel",
    "git",
];

pub fn command_available(name: &str) -> bool {
    let Some(path) = env::var_os("PATH") else {
        return false;
    };
    env::split_paths(&path).any(|dir| dir.join(name).is_file())
}

pub fn is_root() -> bool {
    Command::new("id")
        .arg("-u")
        .output()
        .ok()
        .filter(|output| output.status.success())
        .map(|output| String::from_utf8_lossy(&output.stdout).trim() == "0")
        .unwrap_or(false)
}

pub fn privileged_command(program: &str, args: &[String]) -> Result<Command> {
    if is_root() {
        let mut command = Command::new(program);
        command.args(args);
        return Ok(command);
    }
    if command_available("sudo") {
        let mut command = Command::new("sudo");
        command.arg("--").arg(program).args(args);
        return Ok(command);
    }
    bail!("cannot run {program}: sudo is not available")
}

pub fn install_required_packages() -> Result<()> {
    if !command_available("pacman") {
        bail!("pacman is required to install packages");
    }
    let mut args = vec![
        "-S".to_string(),
        "--needed".to_string(),
        "--noconfirm".to_string(),
    ];
    args.extend(PACKAGES.iter().map(|package| package.to_string()));
    let status = privileged_command("pacman", &args)?
        .status()
        .map_err(|error| anyhow!("failed to run pacman: {error}"))?;
    if !status.success() {
        bail!("pacman failed with status {status}");
    }
    Ok(())
}

fn installed_package_set() -> Result<HashSet<String>> {
    if !command_available("pacman") {
        bail!("pacman is required to query installed packages");
    }
    let output = Command::new("pacman").arg("-Qq").output()?;
    if !output.status.success() {
        bail!("failed to query installed packages with pacman -Qq");
    }
    Ok(String::from_utf8_lossy(&output.stdout)
        .lines()
        .map(str::to_string)
        .collect())
}

pub fn installed_cyan1de_packages() -> Result<Vec<String>> {
    let installed = installed_package_set()?;
    Ok(PACKAGES
        .iter()
        .filter(|package| installed.contains(**package))
        .map(|package| (*package).to_string())
        .collect())
}

pub const SHELL_RUNTIME_PACKAGES: &[&str] = &["quickshell", "qt6-multimedia"];
const MULTIMEDIA_BACKEND_PACKAGE: &str = "qt6-multimedia-ffmpeg";

pub fn missing_shell_runtime_packages() -> Result<Vec<String>> {
    let installed = installed_package_set()?;
    Ok(SHELL_RUNTIME_PACKAGES
        .iter()
        .filter(|package| !installed.contains(**package))
        .map(|package| (*package).to_string())
        .collect())
}

pub fn shell_runtime_install_list(missing: &[String]) -> Vec<String> {
    let mut packages = missing.to_vec();
    if missing.iter().any(|package| package == "qt6-multimedia")
        && !packages
            .iter()
            .any(|package| package == MULTIMEDIA_BACKEND_PACKAGE)
    {
        packages.push(MULTIMEDIA_BACKEND_PACKAGE.to_string());
    }
    packages
}


pub fn refresh_font_cache() {
    if !command_available("fc-cache") {
        return;
    }
    let _ = Command::new("fc-cache")
        .arg("-f")
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status();
}

pub fn install_shell_runtime_packages(missing: &[String]) -> Result<()> {
    if missing.is_empty() {
        return Ok(());
    }
    if !command_available("pacman") {
        bail!("pacman is required to install Quickshell runtime packages");
    }
    let mut args = vec![
        "-S".to_string(),
        "--needed".to_string(),
        "--noconfirm".to_string(),
    ];
    args.extend(shell_runtime_install_list(missing));
    let status = privileged_command("pacman", &args)?
        .status()
        .map_err(|error| anyhow!("failed to run pacman: {error}"))?;
    if !status.success() {
        bail!("pacman failed to install Quickshell runtime packages (status {status})");
    }
    Ok(())
}

pub fn remove_installed_packages() -> Result<Vec<String>> {
    if !command_available("pacman") {
        bail!("pacman is required to remove packages");
    }
    let to_remove = installed_cyan1de_packages()?;
    if to_remove.is_empty() {
        return Ok(to_remove);
    }

    let mut args = vec!["-Rns".to_string(), "--noconfirm".to_string()];
    args.extend(to_remove.iter().cloned());
    let status = privileged_command("pacman", &args)?
        .status()
        .map_err(|error| anyhow!("failed to run pacman: {error}"))?;
    if !status.success() {
        bail!("pacman failed to remove packages (status {status})");
    }
    Ok(to_remove)
}

pub fn set_mime_defaults(home: &Path) {
    if !command_available("xdg-mime") {
        crate::ui::warn("xdg-mime not found; skipping MIME defaults.");
        return;
    }

    let xdg_data_home = env::var_os("XDG_DATA_HOME")
        .map(std::path::PathBuf::from)
        .unwrap_or_else(|| home.join(".local/share"));
    let data_dirs = [
        xdg_data_home.join("applications"),
        std::path::PathBuf::from("/usr/local/share/applications"),
        std::path::PathBuf::from("/usr/share/applications"),
    ];

    let defaults: &[(&str, &[&str])] = &[
        (
            "cyan1de-files.desktop",
            &[
                "inode/directory",
                "application/pdf",
                "image/png",
                "image/jpeg",
                "image/webp",
                "image/gif",
                "image/bmp",
                "image/tiff",
                "image/svg+xml",
                "image/avif",
                "image/heic",
                "video/mp4",
                "video/x-matroska",
                "video/webm",
                "video/ogg",
                "video/quicktime",
                "video/x-msvideo",
                "video/mpeg",
                "audio/mpeg",
                "audio/flac",
                "audio/ogg",
                "audio/opus",
                "audio/wav",
                "audio/x-wav",
                "audio/mp4",
                "audio/aac",
                "audio/x-m4a",
                "text/plain",
                "text/markdown",
                "text/x-markdown",
            ],
        ),
        (
            "firefox.desktop",
            &[
                "text/html",
                "x-scheme-handler/http",
                "x-scheme-handler/https",
            ],
        ),
    ];

    for (desktop, mimes) in defaults {
        let found = data_dirs.iter().any(|dir| dir.join(desktop).is_file());
        if !found {
            crate::ui::note(&format!("skip {desktop} (not installed)"));
            continue;
        }
        let mut command = Command::new("xdg-mime");
        command
            .arg("default")
            .arg(desktop)
            .args(mimes.iter())
            .env("XDG_CURRENT_DESKTOP", "Hyprland");
        match command.status() {
            Ok(status) if status.success() => {
                crate::ui::ok(&format!("default: {desktop} -> {}", mimes.join(" ")));
            }
            _ => crate::ui::warn(&format!("could not set default for {desktop}")),
        }
    }
    if command_available("update-desktop-database") {
        let _ = Command::new("update-desktop-database")
            .arg(xdg_data_home.join("applications"))
            .status();
    }
    if command_available("gtk-update-icon-cache") {
        let _ = Command::new("gtk-update-icon-cache")
            .arg("-f")
            .arg("-t")
            .arg(xdg_data_home.join("icons/hicolor"))
            .status();
    }
    let browser_handlers = home.join(".config/quickshell/files/browser_file_handlers.py");
    if browser_handlers.is_file() {
        let _ = Command::new("python3").arg(&browser_handlers).status();
    }
}

pub fn enable_services() {
    if !command_available("systemctl") {
        return;
    }

    for service in [
        "fprintd.service",
        "bluetooth.service",
        "power-profiles-daemon.service",
        "NetworkManager.service",
    ] {
        let args = vec![
            "enable".to_string(),
            "--now".to_string(),
            service.to_string(),
        ];
        let success = privileged_command("systemctl", &args)
            .ok()
            .and_then(|mut command| {
                command
                    .stdout(Stdio::null())
                    .stderr(Stdio::null())
                    .status()
                    .ok()
            })
            .map(|status| status.success())
            .unwrap_or(false);
        if success {
            crate::ui::ok(&format!("enabled {service}"));
        } else {
            crate::ui::note(&format!(
                "skip {service} (not available or already enabled)"
            ));
        }
    }

    let user_available = Command::new("systemctl")
        .args(["--user", "list-units", "--type", "socket", "--quiet"])
        .status()
        .map(|status| status.success())
        .unwrap_or(false);
    if user_available {
        for unit in [
            "pipewire.socket",
            "pipewire-pulse.socket",
            "wireplumber.service",
        ] {
            let success = Command::new("systemctl")
                .args(["--user", "enable", "--now", unit])
                .stdout(Stdio::null())
                .stderr(Stdio::null())
                .status()
                .map(|status| status.success())
                .unwrap_or(false);
            if success {
                crate::ui::ok(&format!("enabled user {unit}"));
            } else {
                crate::ui::note(&format!("skip user {unit} (not available)"));
            }
        }
    }
}
