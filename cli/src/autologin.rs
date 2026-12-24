use std::env;
use std::fs;
use std::path::{Path, PathBuf};
use std::process::Command;
use std::time::{SystemTime, UNIX_EPOCH};

use anyhow::{bail, Context, Result};

use crate::packages;
use crate::ui;

const GETTY_OVERRIDE_PATH: &str = "/etc/systemd/system/getty@tty1.service.d/autologin.conf";
const BLOCK_START: &str = "# >>> cyan1de autologin >>>";
const BLOCK_END: &str = "# <<< cyan1de autologin <<<";

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum ShellKind {
    Bash,
    Zsh,
    Fish,
    Posix,
}

impl ShellKind {
    fn label(self) -> &'static str {
        match self {
            ShellKind::Bash => "bash",
            ShellKind::Zsh => "zsh",
            ShellKind::Fish => "fish",
            ShellKind::Posix => "sh",
        }
    }
}

pub fn setup_autologin(home: &Path) -> Result<()> {
    ui::heading("Set up autologin");

    if !packages::command_available("systemctl") {
        bail!("systemctl is required to configure tty1 autologin");
    }

    let username = current_username()?;
    let shell = detect_login_shell(&username)?;
    let kind = shell_kind_from_path(&shell)?;
    let config_path = shell_config_path(home, kind);

    ui::note(&format!("User: {username}"));
    ui::note(&format!("Login shell: {shell} ({})", kind.label()));
    ui::note(&format!("Shell startup file: {}", config_path.display()));

    write_autologin_override(&username)?;
    ui::ok(&format!(
        "Configured passwordless autologin on tty1 ({GETTY_OVERRIDE_PATH})"
    ));

    let seed = shell_config_seed(home, kind);
    let changed = update_shell_config(&config_path, kind, &seed)?;
    if changed {
        ui::ok(&format!(
            "Added start-hyprland autostart to {}",
            config_path.display()
        ));
    } else {
        ui::ok(&format!(
            "start-hyprland autostart already configured in {}",
            config_path.display()
        ));
    }

    run_systemctl(&["daemon-reload"], "reload systemd units")?;
    run_systemctl(&["enable", "getty@tty1.service"], "enable tty1 getty")?;
    ui::ok("Reloaded systemd and enabled getty@tty1.service");

    ui::heading("Done");
    ui::ok("Autologin is configured; reboot or log out to start Hyprland on tty1");
    Ok(())
}

fn current_username() -> Result<String> {
    if let Ok(user) = env::var("USER") {
        if !user.trim().is_empty() {
            return validate_username(user.trim());
        }
    }
    if let Ok(user) = env::var("LOGNAME") {
        if !user.trim().is_empty() {
            return validate_username(user.trim());
        }
    }
    let output = Command::new("id")
        .arg("-un")
        .output()
        .context("failed to determine current user with id -un")?;
    if !output.status.success() {
        bail!("failed to determine current user with id -un");
    }
    let user = String::from_utf8_lossy(&output.stdout);
    validate_username(user.trim())
}

fn validate_username(username: &str) -> Result<String> {
    if username.is_empty()
        || !username
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || matches!(c, '_' | '-' | '.'))
    {
        bail!("refusing to configure autologin for invalid username '{username}'");
    }
    Ok(username.to_string())
}

fn detect_login_shell(username: &str) -> Result<String> {
    if let Ok(output) = Command::new("getent").args(["passwd", username]).output() {
        if output.status.success() {
            let passwd = String::from_utf8_lossy(&output.stdout);
            if let Some(shell) = passwd
                .lines()
                .next()
                .and_then(|line| line.split(':').nth(6))
                .map(str::trim)
                .filter(|shell| !shell.is_empty())
            {
                return Ok(shell.to_string());
            }
        }
    }
    if let Ok(shell) = env::var("SHELL") {
        let shell = shell.trim();
        if !shell.is_empty() {
            return Ok(shell.to_string());
        }
    }
    bail!("could not determine the login shell for {username}; set SHELL and try again")
}

fn shell_kind_from_path(shell: &str) -> Result<ShellKind> {
    let name = Path::new(shell)
        .file_name()
        .and_then(|name| name.to_str())
        .unwrap_or(shell)
        .trim_start_matches('-')
        .to_ascii_lowercase();
    match name.as_str() {
        "bash" => Ok(ShellKind::Bash),
        "zsh" => Ok(ShellKind::Zsh),
        "fish" => Ok(ShellKind::Fish),
        "sh" | "dash" | "ash" | "ksh" | "ksh93" | "mksh" | "pdksh" => Ok(ShellKind::Posix),
        _ => bail!(
            "unsupported login shell '{shell}'; supported shells are bash, zsh, fish, sh, dash and ksh"
        ),
    }
}

fn shell_config_path(home: &Path, kind: ShellKind) -> PathBuf {
    match kind {
        ShellKind::Bash => {
            for name in [".bash_profile", ".bash_login", ".profile"] {
                let candidate = home.join(name);
                if candidate.is_file() {
                    return candidate;
                }
            }
            home.join(".bash_profile")
        }
        ShellKind::Zsh => home.join(".zprofile"),
        ShellKind::Fish => {
            let config_home = env::var_os("XDG_CONFIG_HOME")
                .filter(|value| !value.is_empty())
                .map(PathBuf::from)
                .unwrap_or_else(|| home.join(".config"));
            config_home.join("fish/config.fish")
        }
        ShellKind::Posix => home.join(".profile"),
    }
}

fn managed_block(kind: ShellKind) -> &'static str {
    match kind {
        ShellKind::Fish => concat!(
            "# >>> cyan1de autologin >>>\n",
            "if status is-login\n",
            "    if test (tty) = /dev/tty1; and test -z \"$WAYLAND_DISPLAY\"; and test -z \"$DISPLAY\"; and type -q start-hyprland\n",
            "        exec start-hyprland\n",
            "    end\n",
            "end\n",
            "# <<< cyan1de autologin <<<\n",
        ),
        _ => concat!(
            "# >>> cyan1de autologin >>>\n",
            "if [ \"$(tty 2>/dev/null)\" = \"/dev/tty1\" ] && [ -z \"${WAYLAND_DISPLAY:-}\" ] && [ -z \"${DISPLAY:-}\" ] && command -v start-hyprland >/dev/null 2>&1; then\n",
            "    exec start-hyprland\n",
            "fi\n",
            "# <<< cyan1de autologin <<<\n",
        ),
    }
}

fn upsert_managed_block(existing: &str, block: &str) -> String {
    let block = block.trim_end_matches('\n');
    if let (Some(start), Some(end)) = (existing.find(BLOCK_START), existing.find(BLOCK_END)) {
        if end > start {
            let mut rest = &existing[end + BLOCK_END.len()..];
            if let Some(stripped) = rest.strip_prefix('\n') {
                rest = stripped;
            }
            let mut out = String::with_capacity(existing.len() + block.len());
            out.push_str(&existing[..start]);
            out.push_str(block);
            out.push('\n');
            out.push_str(rest);
            return out;
        }
    }

    let mut out = existing.to_string();
    if !out.is_empty() {
        if !out.ends_with('\n') {
            out.push('\n');
        }
        if !out.ends_with("\n\n") {
            out.push('\n');
        }
    }
    out.push_str(block);
    out.push('\n');
    out
}

// When creating a brand-new bash profile, keep interactive shells sourcing
// ~/.bashrc as a normal login profile would.
fn shell_config_seed(home: &Path, kind: ShellKind) -> String {
    if kind == ShellKind::Bash && home.join(".bashrc").is_file() {
        "[[ -f ~/.bashrc ]] && . ~/.bashrc\n".to_string()
    } else {
        String::new()
    }
}

fn update_shell_config(path: &Path, kind: ShellKind, seed: &str) -> Result<bool> {
    let existing = if path.exists() {
        fs::read_to_string(path).with_context(|| format!("unable to read {}", path.display()))?
    } else {
        seed.to_string()
    };
    let updated = upsert_managed_block(&existing, managed_block(kind));
    if updated == existing {
        return Ok(false);
    }
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent)
            .with_context(|| format!("unable to create {}", parent.display()))?;
    }
    fs::write(path, updated).with_context(|| format!("unable to write {}", path.display()))?;
    Ok(true)
}

fn autologin_override(username: &str) -> String {
    format!(
        "[Service]\nExecStart=\nExecStart=-/usr/bin/agetty --autologin {username} --noclear %I $TERM\n"
    )
}

fn write_autologin_override(username: &str) -> Result<()> {
    let stamp = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default()
        .as_nanos();
    let temp = env::temp_dir().join(format!(
        "cyanctl-autologin-{}-{stamp}.conf",
        std::process::id()
    ));
    fs::write(&temp, autologin_override(username))
        .with_context(|| format!("unable to create temporary file {}", temp.display()))?;

    let args = vec![
        "-Dm644".to_string(),
        temp.to_string_lossy().into_owned(),
        GETTY_OVERRIDE_PATH.to_string(),
    ];
    let result = (|| -> Result<()> {
        let status = packages::privileged_command("install", &args)?
            .status()
            .context("failed to run install with elevated privileges")?;
        if !status.success() {
            bail!("failed to write {GETTY_OVERRIDE_PATH} (install exited with {status})");
        }
        Ok(())
    })();
    let _ = fs::remove_file(&temp);
    result
}

fn run_systemctl(args: &[&str], description: &str) -> Result<()> {
    let args: Vec<String> = args.iter().map(|arg| (*arg).to_string()).collect();
    let status = packages::privileged_command("systemctl", &args)?
        .status()
        .with_context(|| format!("failed to {description}"))?;
    if !status.success() {
        bail!("failed to {description} (systemctl exited with {status})");
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn temp_home(label: &str) -> PathBuf {
        let stamp = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap()
            .as_nanos();
        let dir = env::temp_dir().join(format!(
            "cyanctl-autologin-test-{label}-{}-{stamp}",
            std::process::id()
        ));
        fs::create_dir_all(&dir).unwrap();
        dir
    }

    #[test]
    fn identifies_supported_shells() {
        assert_eq!(shell_kind_from_path("/bin/bash").unwrap(), ShellKind::Bash);
        assert_eq!(
            shell_kind_from_path("/usr/bin/zsh").unwrap(),
            ShellKind::Zsh
        );
        assert_eq!(shell_kind_from_path("/bin/fish").unwrap(), ShellKind::Fish);
        assert_eq!(shell_kind_from_path("/bin/sh").unwrap(), ShellKind::Posix);
        assert_eq!(shell_kind_from_path("/bin/dash").unwrap(), ShellKind::Posix);
        assert_eq!(shell_kind_from_path("/bin/ksh").unwrap(), ShellKind::Posix);
        assert!(shell_kind_from_path("/bin/tcsh").is_err());
    }

    #[test]
    fn writes_autologin_override() {
        let content = autologin_override("alice");
        assert!(content.contains("[Service]\n"));
        assert!(content.contains("\nExecStart=\n"));
        assert!(
            content.contains("ExecStart=-/usr/bin/agetty --autologin alice --noclear %I $TERM\n")
        );
    }

    #[test]
    fn upsert_is_idempotent_and_replaces_managed_block() {
        let block = managed_block(ShellKind::Fish);
        let existing = "fish_add_path -g $HOME/.local/bin\n";
        let once = upsert_managed_block(existing, block);
        assert!(once.starts_with(existing));
        assert_eq!(once.matches(BLOCK_START).count(), 1);
        assert!(once.contains("exec start-hyprland"));
        assert_eq!(upsert_managed_block(&once, block), once);

        let stale = once.replace("exec start-hyprland", "exec old-hyprland");
        let updated = upsert_managed_block(&stale, block);
        assert!(!updated.contains("old-hyprland"));
        assert_eq!(updated.matches(BLOCK_START).count(), 1);
        assert_eq!(updated, once);
    }

    #[test]
    fn selects_shell_startup_files() {
        let home = temp_home("paths");
        assert_eq!(
            shell_config_path(&home, ShellKind::Bash),
            home.join(".bash_profile")
        );
        assert_eq!(
            shell_config_path(&home, ShellKind::Zsh),
            home.join(".zprofile")
        );
        assert_eq!(
            shell_config_path(&home, ShellKind::Posix),
            home.join(".profile")
        );

        fs::write(home.join(".profile"), "# profile\n").unwrap();
        assert_eq!(
            shell_config_path(&home, ShellKind::Bash),
            home.join(".profile")
        );
        fs::write(home.join(".bash_profile"), "# bash profile\n").unwrap();
        assert_eq!(
            shell_config_path(&home, ShellKind::Bash),
            home.join(".bash_profile")
        );
        fs::remove_dir_all(&home).unwrap();
    }

    #[test]
    fn updates_shell_config_without_touching_existing_lines() {
        let home = temp_home("update");
        let bash_profile = home.join(".bash_profile");
        fs::write(&bash_profile, "# existing\n").unwrap();
        let initially_changed = update_shell_config(&bash_profile, ShellKind::Bash, "").unwrap();
        assert!(initially_changed);
        let content = fs::read_to_string(&bash_profile).unwrap();
        assert!(content.starts_with("# existing\n\n"));
        assert!(content.contains("exec start-hyprland"));
        let second_run = update_shell_config(&bash_profile, ShellKind::Bash, "").unwrap();
        assert!(!second_run);
        assert_eq!(fs::read_to_string(&bash_profile).unwrap(), content);

        let fish_config = home.join(".config/fish/config.fish");
        assert!(update_shell_config(&fish_config, ShellKind::Fish, "").unwrap());
        let fish = fs::read_to_string(&fish_config).unwrap();
        assert!(fish.contains("if status is-login"));
        assert!(fish.contains("exec start-hyprland"));
        fs::remove_dir_all(&home).unwrap();
    }

    #[test]
    fn new_bash_profile_keeps_sourcing_bashrc() {
        let home = temp_home("bashrc-seed");
        fs::write(home.join(".bashrc"), "alias ls='ls --color=auto'\n").unwrap();
        let seed = shell_config_seed(&home, ShellKind::Bash);
        let profile = home.join(".bash_profile");
        assert!(update_shell_config(&profile, ShellKind::Bash, &seed).unwrap());
        let content = fs::read_to_string(&profile).unwrap();
        assert!(content.starts_with("[[ -f ~/.bashrc ]] && . ~/.bashrc\n"));
        assert!(content.contains("exec start-hyprland"));
        assert_eq!(shell_config_seed(&home, ShellKind::Fish), "");
        fs::remove_dir_all(&home).unwrap();
    }
}
