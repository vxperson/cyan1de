mod assets;
mod autologin;
mod backup;
mod commit;
mod install;
mod packages;
mod paths;
mod ui;
mod update;

use std::path::PathBuf;
use std::process::ExitCode;

use anyhow::Result;
use clap::{Args, Parser, Subcommand};

#[derive(Parser)]
#[command(
    name = "cyanctl",
    version,
    about = "Manage the cyan1de Hyprland + Quickshell desktop",
    long_about = "Install, update, repair, remove, back up and configure the cyan1de desktop on Arch Linux."
)]
struct Cli {
    #[command(subcommand)]
    command: Commands,
}

#[derive(Subcommand)]
enum Commands {
    /// Install the cyan1de dotfiles into ~/.config (optionally installing packages)
    Install(InstallArgs),
    /// Remove the installed dotfiles (optionally removing packages installed by cyan1de)
    Remove(RemoveArgs),
    /// Update cyanctl with the latest GitHub release and refresh the dotfiles
    Update(UpdateArgs),
    /// Verify and repair the current installation without touching user settings
    Repair(RepairArgs),
    /// Back up all cyan1de settings to a .cyanset file
    #[command(alias = "export")]
    Backup(BackupArgs),
    /// Import a .cyanset backup and restore all cyan1de settings
    #[command(alias = "restore")]
    Import(ImportArgs),
    /// Set up passwordless autologin on tty1 and start Hyprland from the login shell
    #[command(name = "setup-autologin")]
    SetupAutologin,
}

#[derive(Args)]
struct InstallArgs {
    /// Install the required packages with pacman without asking
    #[arg(long, conflicts_with = "no_packages")]
    packages: bool,
    /// Skip package installation
    #[arg(long)]
    no_packages: bool,
    /// Answer yes to prompts (installs packages when no package flag is passed)
    #[arg(long)]
    yes: bool,
    /// Install the configuration from a specific GitHub commit instead of the embedded version
    #[arg(long, value_name = "COMMIT ID")]
    commit: Option<String>,
}

#[derive(Args)]
struct RemoveArgs {
    /// Also remove the packages installed by cyan1de without asking
    #[arg(long, conflicts_with = "no_packages")]
    packages: bool,
    /// Do not remove packages
    #[arg(long)]
    no_packages: bool,
    /// Skip the dotfile-removal confirmation prompt
    #[arg(long)]
    yes: bool,
    /// Show what would be removed without deleting anything
    #[arg(long)]
    dry_run: bool,
}

#[derive(Args)]
struct UpdateArgs {
    /// Check for a newer release without installing it
    #[arg(long)]
    check: bool,
    /// Reinstall the release even when the version matches
    #[arg(long)]
    force: bool,
    /// Only update the cyanctl package; leave the installed dotfiles untouched
    #[arg(long)]
    no_config: bool,
}

#[derive(Args)]
struct RepairArgs {
    /// Show what would be repaired without changing files
    #[arg(long)]
    dry_run: bool,
    /// Skip installing missing Quickshell runtime packages
    #[arg(long)]
    no_packages: bool,
}

#[derive(Args)]
struct BackupArgs {
    /// Output .cyanset path (defaults to cyan1de-<timestamp>.cyanset in the current directory)
    file: Option<PathBuf>,
    /// Overwrite the output file if it already exists
    #[arg(long)]
    force: bool,
}

#[derive(Args)]
struct ImportArgs {
    /// .cyanset backup file to import
    file: PathBuf,
}

fn run(cli: Cli) -> Result<()> {
    let home = paths::home()?;
    match cli.command {
        Commands::Install(args) => install::install(
            &home,
            &install::InstallOptions {
                install_packages: args.packages,
                no_packages: args.no_packages,
                yes: args.yes,
                commit: args.commit,
            },
        ),
        Commands::Remove(args) => install::remove(
            &home,
            &install::RemoveOptions {
                remove_packages: args.packages,
                no_packages: args.no_packages,
                yes: args.yes,
                dry_run: args.dry_run,
            },
        ),
        Commands::Update(args) => update::update(&update::UpdateOptions {
            check: args.check,
            force: args.force,
            no_config: args.no_config,
        }),
        Commands::Repair(args) => {
            install::repair(&home, args.dry_run, args.no_packages)?;
            Ok(())
        }
        Commands::Backup(args) => {
            backup::backup_settings(&home, args.file.as_deref(), args.force)?;
            Ok(())
        }
        Commands::Import(args) => {
            backup::import_settings(&home, &args.file)?;
            Ok(())
        }
        Commands::SetupAutologin => autologin::setup_autologin(&home),
    }
}

fn main() -> ExitCode {
    let cli = Cli::parse();
    match run(cli) {
        Ok(()) => ExitCode::SUCCESS,
        Err(error) => {
            ui::error(&format!("{error:#}"));
            ExitCode::FAILURE
        }
    }
}
