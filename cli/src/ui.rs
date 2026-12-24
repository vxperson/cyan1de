use std::io::{self, IsTerminal, Write};

fn colors_enabled() -> bool {
    io::stdout().is_terminal() && std::env::var_os("NO_COLOR").is_none()
}

pub fn bold(text: &str) -> String {
    if colors_enabled() {
        format!("\x1b[1m{text}\x1b[0m")
    } else {
        text.to_string()
    }
}

pub fn cyan(text: &str) -> String {
    if colors_enabled() {
        format!("\x1b[36m{text}\x1b[0m")
    } else {
        text.to_string()
    }
}

pub fn dim(text: &str) -> String {
    if colors_enabled() {
        format!("\x1b[2m{text}\x1b[0m")
    } else {
        text.to_string()
    }
}

pub fn green(text: &str) -> String {
    if colors_enabled() {
        format!("\x1b[32m{text}\x1b[0m")
    } else {
        text.to_string()
    }
}

pub fn yellow(text: &str) -> String {
    if colors_enabled() {
        format!("\x1b[33m{text}\x1b[0m")
    } else {
        text.to_string()
    }
}

pub fn red(text: &str) -> String {
    if colors_enabled() {
        format!("\x1b[31m{text}\x1b[0m")
    } else {
        text.to_string()
    }
}

pub fn heading(title: &str) {
    println!("\n{} {}", cyan("━━"), bold(title));
}

pub fn ok(message: &str) {
    println!("  {} {}", green("✓"), message);
}

pub fn note(message: &str) {
    println!("  {} {}", dim("·"), message);
}

pub fn warn(message: &str) {
    println!("  {} {}", yellow("!"), message);
}

pub fn error(message: &str) {
    eprintln!("  {} {}", red("✗"), message);
}

pub fn prompt_yes_no(question: &str, default_yes: bool) -> Result<bool, io::Error> {
    let suffix = if default_yes { "[Y/n]" } else { "[y/N]" };
    loop {
        print!("  {} {} {} ", yellow("▸"), question, dim(suffix));
        io::stdout().flush()?;
        let mut line = String::new();
        let read = io::stdin().read_line(&mut line)?;
        if read == 0 {
            println!();
            return Ok(default_yes);
        }
        let answer = line.trim().to_ascii_lowercase();
        if answer.is_empty() {
            return Ok(default_yes);
        }
        match answer.as_str() {
            "y" | "yes" => return Ok(true),
            "n" | "no" => return Ok(false),
            _ => println!("  Please answer yes or no."),
        }
    }
}

pub fn stdin_is_terminal() -> bool {
    io::stdin().is_terminal()
}
