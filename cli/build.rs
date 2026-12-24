use std::env;
use std::fs;
use std::os::unix::fs::PermissionsExt;
use std::path::{Path, PathBuf};

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let manifest_dir = PathBuf::from(env::var("CARGO_MANIFEST_DIR")?);
    let config_dir = manifest_dir
        .parent()
        .ok_or("CARGO_MANIFEST_DIR has no parent")?
        .join("config");
    let out_dir = PathBuf::from(env::var("OUT_DIR")?);

    println!("cargo:rerun-if-changed={}", config_dir.display());
    println!(
        "cargo:rerun-if-changed={}",
        manifest_dir.join("build.rs").display()
    );

    let mut assets = Vec::new();
    collect_assets(&config_dir, &config_dir, &mut assets)?;
    assets.sort_by(|a, b| a.path.cmp(&b.path));

    let mut generated = String::from("pub static ASSETS: &[EmbeddedAsset] = &[\n");
    for asset in assets {
        match asset.kind {
            Kind::Dir => {
                generated.push_str(&format!(
                    "    EmbeddedAsset {{ path: {:?}, kind: AssetKind::Dir, mode: 0o{:o}, link: \"\", data: &[] }},\n",
                    asset.path, asset.mode
                ));
            }
            Kind::File => {
                generated.push_str(&format!(
                    "    EmbeddedAsset {{ path: {:?}, kind: AssetKind::File, mode: 0o{:o}, link: \"\", data: include_bytes!({:?}) }},\n",
                    asset.path,
                    asset.mode,
                    asset.source.to_string_lossy().as_ref()
                ));
            }
            Kind::Symlink => {
                generated.push_str(&format!(
                    "    EmbeddedAsset {{ path: {:?}, kind: AssetKind::Symlink, mode: 0, link: {:?}, data: &[] }},\n",
                    asset.path, asset.link
                ));
            }
        }
    }
    generated.push_str("];\n");

    fs::write(out_dir.join("embedded_assets.rs"), generated)?;
    Ok(())
}

enum Kind {
    Dir,
    File,
    Symlink,
}

struct WalkedAsset {
    path: String,
    kind: Kind,
    mode: u32,
    link: String,
    source: PathBuf,
}

fn collect_assets(
    root: &Path,
    current: &Path,
    out: &mut Vec<WalkedAsset>,
) -> Result<(), Box<dyn std::error::Error>> {
    let mut children: Vec<PathBuf> = fs::read_dir(current)?
        .filter_map(|entry| entry.ok().map(|entry| entry.path()))
        .collect();
    children.sort();

    for path in children {
        let name = path
            .file_name()
            .and_then(|name| name.to_str())
            .unwrap_or_default();
        if name == "__pycache__" || name == ".DS_Store" {
            continue;
        }
        if path.extension().and_then(|ext| ext.to_str()) == Some("pyc") {
            continue;
        }

        let rel = path.strip_prefix(root)?;
        let rel_string = rel
            .components()
            .map(|component| component.as_os_str().to_string_lossy())
            .collect::<Vec<_>>()
            .join("/");
        println!("cargo:rerun-if-changed={}", path.display());

        let metadata = fs::symlink_metadata(&path)?;
        if metadata.file_type().is_symlink() {
            let target = fs::read_link(&path)?;
            out.push(WalkedAsset {
                path: rel_string,
                kind: Kind::Symlink,
                mode: 0,
                link: target.to_string_lossy().into_owned(),
                source: path,
            });
        } else if metadata.is_dir() {
            out.push(WalkedAsset {
                path: rel_string,
                kind: Kind::Dir,
                mode: metadata.permissions().mode() & 0o777,
                link: String::new(),
                source: path.clone(),
            });
            collect_assets(root, &path, out)?;
        } else if metadata.is_file() {
            out.push(WalkedAsset {
                path: rel_string,
                kind: Kind::File,
                mode: metadata.permissions().mode() & 0o777,
                link: String::new(),
                source: path,
            });
        }
    }
    Ok(())
}
