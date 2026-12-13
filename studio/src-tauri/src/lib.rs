use serde_json::Value;
use std::io::{Read, Write};
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::time::{Duration, Instant};
use tauri::Manager;

#[cfg(windows)]
use std::os::windows::process::CommandExt;

#[cfg(windows)]
const CREATE_NO_WINDOW: u32 = 0x0800_0000;

const ACTION_TIMEOUT: Duration = Duration::from_secs(240);

fn powershell_path() -> PathBuf {
    if let Ok(system_root) = std::env::var("SystemRoot") {
        let candidate = PathBuf::from(system_root)
            .join("System32")
            .join("WindowsPowerShell")
            .join("v1.0")
            .join("powershell.exe");
        if candidate.is_file() {
            return candidate;
        }
    }
    PathBuf::from("powershell.exe")
}

fn dev_root() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .parent()
        .map(|path| path.to_path_buf())
        .unwrap_or_else(|| PathBuf::from("."))
}

fn backend_script(app: &tauri::AppHandle) -> Result<PathBuf, String> {
    if cfg!(debug_assertions) {
        let dev_script = dev_root().join("backend").join("Teshii.Api.ps1");
        if dev_script.is_file() {
            return Ok(dev_script);
        }
    }

    let mut candidates: Vec<PathBuf> = Vec::new();
    if let Ok(resource_dir) = app.path().resource_dir() {
        candidates.push(resource_dir.join("backend").join("Teshii.Api.ps1"));
        candidates.push(resource_dir.join("resources").join("backend").join("Teshii.Api.ps1"));
        candidates.push(resource_dir.join("_up_").join("backend").join("Teshii.Api.ps1"));
    }
    candidates.push(dev_root().join("backend").join("Teshii.Api.ps1"));

    for candidate in &candidates {
        if candidate.is_file() {
            return Ok(candidate.clone());
        }
    }

    Err(format!(
        "The local Studio engine is missing. Expected Teshii.Api.ps1 next to the application ({}).",
        candidates
            .first()
            .map(|path| path.display().to_string())
            .unwrap_or_else(|| "backend\\Teshii.Api.ps1".to_string())
    ))
}

fn sample_dir(app: &tauri::AppHandle) -> Option<PathBuf> {
    let dev_samples = dev_root().join("resources").join("samples");
    if cfg!(debug_assertions) && dev_samples.is_dir() {
        return Some(dev_samples);
    }
    if let Ok(resource_dir) = app.path().resource_dir() {
        for candidate in [resource_dir.join("resources").join("samples"), resource_dir.join("samples")] {
            if candidate.is_dir() {
                return Some(candidate);
            }
        }
    }
    if dev_samples.is_dir() {
        return Some(dev_samples);
    }
    None
}

fn simplify_path(path: &Path) -> PathBuf {
    let text = path.to_string_lossy();
    if let Some(rest) = text.strip_prefix(r"\\?\UNC\") {
        return PathBuf::from(format!(r"\\{rest}"));
    }
    if let Some(rest) = text.strip_prefix(r"\\?\") {
        return PathBuf::from(rest);
    }
    path.to_path_buf()
}

fn run_action(script: &PathBuf, samples: Option<&PathBuf>, action: &str, payload: &Value) -> Result<Value, String> {
    let input = serde_json::to_vec(payload).map_err(|error| format!("The action payload could not be encoded: {error}"))?;

    let mut command = Command::new(powershell_path());
    command
        .arg("-NoLogo")
        .arg("-NoProfile")
        .arg("-NonInteractive")
        .arg("-ExecutionPolicy")
        .arg("Bypass")
        .arg("-File")
        .arg(simplify_path(script))
        .arg("-Action")
        .arg(action)
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .env("PSModulePath", std::env::var("PSModulePath").unwrap_or_default());

    if let Some(samples) = samples {
        command.env("TESHII_SAMPLE_DIR", simplify_path(samples));
    }

    #[cfg(windows)]
    command.creation_flags(CREATE_NO_WINDOW);

    let mut child = command
        .spawn()
        .map_err(|error| format!("PowerShell could not be started: {error}"))?;

    if let Some(mut stdin) = child.stdin.take() {
        stdin
            .write_all(&input)
            .map_err(|error| format!("The action payload could not be sent to PowerShell: {error}"))?;
        let _ = stdin.flush();
    }

    let mut stdout = child.stdout.take().ok_or_else(|| "PowerShell stdout was unavailable.".to_string())?;
    let mut stderr = child.stderr.take().ok_or_else(|| "PowerShell stderr was unavailable.".to_string())?;

    let stdout_reader = std::thread::spawn(move || {
        let mut buffer = Vec::new();
        let _ = stdout.read_to_end(&mut buffer);
        buffer
    });
    let stderr_reader = std::thread::spawn(move || {
        let mut buffer = Vec::new();
        let _ = stderr.read_to_end(&mut buffer);
        buffer
    });

    let started = Instant::now();
    let mut timed_out = false;
    loop {
        match child.try_wait() {
            Ok(Some(_)) => break,
            Ok(None) => {}
            Err(error) => {
                let _ = child.kill();
                return Err(format!("PowerShell could not be monitored: {error}"));
            }
        }
        if started.elapsed() > ACTION_TIMEOUT {
            timed_out = true;
            let _ = child.kill();
            break;
        }
        std::thread::sleep(Duration::from_millis(25));
    }

    let out = stdout_reader.join().unwrap_or_default();
    let err = stderr_reader.join().unwrap_or_default();

    if timed_out {
        return Err(format!(
            "The Studio engine did not answer within {} seconds. The action was stopped.",
            ACTION_TIMEOUT.as_secs()
        ));
    }

    let text = String::from_utf8_lossy(&out);
    let trimmed = text.trim().trim_start_matches('\u{feff}').trim();
    if trimmed.is_empty() {
        let stderr_text = String::from_utf8_lossy(&err);
        let detail: String = stderr_text.trim().chars().take(600).collect();
        return Err(if detail.is_empty() {
            "The Studio engine returned no output.".to_string()
        } else {
            format!("The Studio engine returned no output. {detail}")
        });
    }

    if let Ok(value) = serde_json::from_str::<Value>(trimmed) {
        return Ok(value);
    }

    // The engine may print a stray line before the envelope; recover the outermost JSON object.
    if let (Some(start), Some(end)) = (trimmed.find('{'), trimmed.rfind('}')) {
        if end > start {
            if let Ok(value) = serde_json::from_str::<Value>(&trimmed[start..=end]) {
                return Ok(value);
            }
        }
    }

    let stderr_text = String::from_utf8_lossy(&err);
    let detail: String = stderr_text.trim().chars().take(600).collect();
    Err(format!(
        "The Studio engine returned unreadable output.{}",
        if detail.is_empty() { String::new() } else { format!(" {detail}") }
    ))
}

#[tauri::command]
async fn studio_action(app: tauri::AppHandle, action: String, payload: Value) -> Result<Value, String> {
    let script = backend_script(&app)?;
    let samples = sample_dir(&app);
    tauri::async_runtime::spawn_blocking(move || run_action(&script, samples.as_ref(), &action, &payload))
        .await
        .map_err(|error| format!("The Studio engine task failed: {error}"))?
}

#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() {
    tauri::Builder::default()
        .plugin(tauri_plugin_dialog::init())
        .plugin(tauri_plugin_fs::init())
        .plugin(tauri_plugin_opener::init())
        .invoke_handler(tauri::generate_handler![studio_action])
        .setup(|app| {
            if let Some(window) = app.get_webview_window("main") {
                let _ = window.set_min_size(Some(tauri::LogicalSize::new(1024.0, 680.0)));
            }
            Ok(())
        })
        .run(tauri::generate_context!())
        .expect("error while running Teshii Studio");
}
