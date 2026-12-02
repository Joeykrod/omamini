use std::env;
use std::io::{self, BufRead, Read, Write};
use std::net::{TcpStream, ToSocketAddrs};
use std::time::Duration;

const DEFAULT_BASE: &str = "http://10.10.10.1:11434/v1";
const DEFAULT_MODEL: &str = "llama3.2";
const VERSION: &str = "opencode-lite 0.1.0 (x86-64-v1, no-avx)";

fn usage() {
    println!("{}", VERSION);
    println!();
    println!("Usage:");
    println!("  opencode [options] [prompt]");
    println!("  opencode --help");
    println!("  opencode --version");
    println!();
    println!("Options:");
    println!("  -h, --help                 Show this help");
    println!("  -v, --version              Show version");
    println!("  -m, --model MODEL          Model name (default: {}, env: OPENCODE_MODEL/OLLAMA_MODEL)", DEFAULT_MODEL);
    println!("  -b, --base URL             API base URL (default: {}, env: OPENCODE_BASE_URL/OLLAMA_HOST/OPENAI_BASE_URL)", DEFAULT_BASE);
    println!("  -s, --system TEXT          System prompt");
    println!("  -p, --prompt TEXT          Single prompt (non-interactive)");
    println!("      --offline              Do not make network calls; print status and exit");
    println!();
    println!("Interactive commands:");
    println!("  /help    Show help");
    println!("  /exit    Exit");
    println!("  /model   Show current model");
    println!("  /base    Show current base URL");
    println!();
    println!("Environment:");
    println!("  OPENCODE_BASE_URL, OLLAMA_HOST, OPENAI_BASE_URL");
    println!("  OPENCODE_MODEL, OLLAMA_MODEL");
    println!("  OPENAI_API_KEY, OPENCODE_API_KEY (optional)");
    println!();
    println!("Notes:");
    println!("  Lightweight pre-AVX x86-64-v1 client for Omarchy Lite.");
    println!("  Supports OpenAI-compatible chat/completions endpoints, including Ollama at http://10.10.10.1:11434/v1.");
    println!("  Offline/no-network use is graceful; --help and --offline work without connectivity.");
}

fn get_env_any(keys: &[&str]) -> Option<String> {
    for k in keys {
        if let Ok(v) = env::var(k) {
            if !v.trim().is_empty() { return Some(v); }
        }
    }
    None
}

fn normalize_base(base: &str) -> String {
    let b = base.trim().trim_end_matches('/').to_string();
    if b.starts_with("http://") || b.starts_with("https://") {
        b
    } else {
        format!("http://{}/v1", b)
    }
}

fn build_endpoint(base: &str) -> String {
    let b = base.trim_end_matches('/');
    if b.contains("/chat/completions") { return b.to_string(); }
    if b.ends_with("/v1") { format!("{}/chat/completions", b) }
    else { format!("{}/v1/chat/completions", b) }
}

fn parse_url(url: &str) -> Result<(String, u16, String, bool), String> {
    let (https, rest) = if let Some(r) = url.strip_prefix("https://") { (true, r) }
    else if let Some(r) = url.strip_prefix("http://") { (false, r) }
    else { return Err(format!("Invalid URL: {}", url)); };
    let (hostport, path) = match rest.find('/') {
        Some(i) => (&rest[..i], &rest[i..]),
        None => (rest, "/"),
    };
    let (host, port) = if let Some(i) = hostport.rfind(':') {
        if hostport[i+1..].chars().all(|c| c.is_ascii_digit()) {
            let p = hostport[i+1..].parse::<u16>().map_err(|_| "Invalid port".to_string())?;
            (hostport[..i].to_string(), p)
        } else { (hostport.to_string(), if https {443} else {80}) }
    } else { (hostport.to_string(), if https {443} else {80}) };
    let path = if path.is_empty() { "/".to_string() } else { path.to_string() };
    Ok((host, port, path, https))
}

fn json_escape(s: &str) -> String {
    let mut o = String::with_capacity(s.len()+8);
    for c in s.chars() {
        match c {
            '\\' => o.push_str("\\\\"),
            '"' => o.push_str("\\\""),
            '\n' => o.push_str("\\n"),
            '\r' => o.push_str("\\r"),
            '\t' => o.push_str("\\t"),
            c if c < '\u{20}' => o.push_str(&format!("\\u{:04x}", c as u32)),
            c => o.push(c),
        }
    }
    o
}

fn find_json_string(json: &str, key: &str) -> Option<String> {
    let pat = format!("\"{}\"", key);
    let mut pos = 0;
    while let Some(i) = json[pos..].find(&pat) {
        let mut p = pos + i + pat.len();
        let bytes = json.as_bytes();
        while p < bytes.len() && bytes[p].is_ascii_whitespace() { p += 1; }
        if p >= bytes.len() || bytes[p] != b':' { pos = p; continue; }
        p += 1;
        while p < bytes.len() && bytes[p].is_ascii_whitespace() { p += 1; }
        if p >= bytes.len() || bytes[p] != b'"' { pos = p; continue; }
        p += 1;
        let mut out = String::new();
        while p < bytes.len() {
            let c = bytes[p] as char;
            p += 1;
            if c == '"' { return Some(out); }
            if c == '\\' {
                if p >= bytes.len() { break; }
                let e = bytes[p] as char; p += 1;
                match e {
                    'n' => out.push('\n'),
                    'r' => out.push('\r'),
                    't' => out.push('\t'),
                    '"' | '\\' | '/' => out.push(e),
                    'u' => {
                        if p + 4 <= bytes.len() {
                            if let Ok(code) = u16::from_str_radix(&json[p..p+4], 16) {
                                if let Some(ch) = char::from_u32(code as u32) { out.push(ch); }
                            }
                            p += 4;
                        }
                    }
                    _ => out.push(e),
                }
            } else {
                out.push(c);
            }
        }
        pos = p;
    }
    None
}

fn extract_content(json: &str) -> Option<String> {
    let search = json.find("\"choices\"").map(|i| &json[i..]).unwrap_or(json);
    let msg_start = search.find("\"message\"").map(|i| &search[i..]).unwrap_or(search);
    find_json_string(msg_start, "content").or_else(|| find_json_string(search, "text"))
}

fn extract_error(json: &str) -> Option<String> {
    let search = json.find("\"error\"").map(|i| &json[i..]).unwrap_or(json);
    find_json_string(search, "message")
}

fn chat_once(base: &str, model: &str, system_prompt: &str, prompt: &str, api_key: Option<&str>) -> i32 {
    let endpoint = build_endpoint(base);
    let (host, port, path, https) = match parse_url(&endpoint) {
        Ok(v) => v,
        Err(e) => { eprintln!("{}", e); return 1; }
    };
    if https {
        eprintln!("HTTPS is not supported by this pre-AVX lite client. Use http:// (e.g. Ollama at {}).", DEFAULT_BASE);
        return 1;
    }
    let body = format!(
        "{{\"model\":\"{}\",\"messages\":[{{\"role\":\"system\",\"content\":\"{}\"}},{{\"role\":\"user\",\"content\":\"{}\"}}],\"stream\":false}}",
        json_escape(model), json_escape(system_prompt), json_escape(prompt)
    );
    let auth = match api_key {
        Some(k) if !k.is_empty() => format!("Authorization: Bearer {}\r\n", k),
        _ => String::new(),
    };
    let req = format!(
        "POST {} HTTP/1.1\r\nHost: {}:{}\r\nContent-Type: application/json\r\nAccept: application/json\r\nUser-Agent: omarchy-lite-opencode/0.1\r\nConnection: close\r\n{}Content-Length: {}\r\n\r\n{}",
        path, host, port, auth, body.len(), body
    );

    let addr = format!("{}:{}", host, port);
    let mut addrs = match addr.to_socket_addrs() {
        Ok(a) => a,
        Err(e) => {
            eprintln!("Connection error: cannot resolve {} ({})", addr, e);
            eprintln!("Tip: check network/LAN and model server. Default Ollama: {}", DEFAULT_BASE);
            return 1;
        }
    };
    let mut stream = None;
    let mut last_err = None;
    for a in addrs {
        match TcpStream::connect_timeout(&a, Duration::from_secs(10)) {
            Ok(s) => { stream = Some(s); break; }
            Err(e) => last_err = Some(e),
        }
    }
    let mut stream = match stream {
        Some(s) => s,
        None => {
            if let Some(e) = last_err { eprintln!("Connection error: cannot connect to {} ({})", addr, e); }
            else { eprintln!("Connection error: cannot connect to {}", addr); }
            eprintln!("Tip: check network/LAN and model server. Default Ollama: {}", DEFAULT_BASE);
            return 1;
        }
    };
    let _ = stream.set_read_timeout(Some(Duration::from_secs(60)));
    let _ = stream.set_write_timeout(Some(Duration::from_secs(20)));
    if let Err(e) = stream.write_all(req.as_bytes()) { eprintln!("Send failed: {}", e); return 1; }
    let mut resp = String::new();
    if let Err(e) = stream.read_to_string(&mut resp) { eprintln!("Read failed: {}", e); return 1; }

    let status = resp.lines().next()
        .and_then(|l| l.split_whitespace().nth(1))
        .and_then(|s| s.parse::<i32>().ok())
        .unwrap_or(0);
    let json = resp.split("\r\n\r\n").nth(1)
        .or_else(|| resp.split("\n\n").nth(1))
        .unwrap_or(&resp);

    if (200..300).contains(&status) {
        if let Some(content) = extract_content(json) {
            println!("{}", content);
            return 0;
        }
    }
    if let Some(err) = extract_error(json) {
        eprintln!("API error ({}): {}", status, err);
    } else {
        let preview: String = json.chars().take(400).collect();
        eprintln!("Request failed ({}). Response:\n{}", status, preview);
    }
    1
}

fn main() {
    let mut args: Vec<String> = env::args().skip(1).collect();
    let mut base = get_env_any(&["OPENCODE_BASE_URL","OPENAI_BASE_URL","OLLAMA_HOST"]).unwrap_or_else(|| DEFAULT_BASE.to_string());
    base = normalize_base(&base);
    let mut model = get_env_any(&["OPENCODE_MODEL","OLLAMA_MODEL"]).unwrap_or_else(|| DEFAULT_MODEL.to_string());
    let mut system_prompt = "You are a helpful coding assistant running on Omarchy Lite.".to_string();
    let mut prompt_arg: Option<String> = None;
    let mut offline = false;

    let mut i = 0;
    while i < args.len() {
        match args[i].as_str() {
            "-h"|"--help" => { usage(); return; }
            "-v"|"--version" => { println!("{}", VERSION); return; }
            "--offline" => { offline = true; i += 1; }
            "-m"|"--model" => { if i+1 < args.len() { model = args[i+1].clone(); i+=2; } else { eprintln!("--model requires a value"); std::process::exit(2); } }
            "-b"|"--base" => { if i+1 < args.len() { base = normalize_base(&args[i+1]); i+=2; } else { eprintln!("--base requires a value"); std::process::exit(2); } }
            "-s"|"--system" => { if i+1 < args.len() { system_prompt = args[i+1].clone(); i+=2; } else { eprintln!("--system requires a value"); std::process::exit(2); } }
            "-p"|"--prompt" => { if i+1 < args.len() { prompt_arg = Some(args[i+1].clone()); i+=2; } else { eprintln!("--prompt requires a value"); std::process::exit(2); } }
            s if s.starts_with('-') => { eprintln!("Unknown option: {}\nUse --help for usage.", s); std::process::exit(2); }
            _ => { prompt_arg = Some(args[i..].join(" ")); break; }
        }
    }

    let api_key = get_env_any(&["OPENCODE_API_KEY","OPENAI_API_KEY"]);

    if offline {
        println!("{}", VERSION);
        println!("Base: {}", base);
        println!("Model: {}", model);
        println!("Offline mode: no network calls made.");
        return;
    }

    if let Some(p) = prompt_arg {
        let rc = chat_once(&base, &model, &system_prompt, &p, api_key.as_deref());
        std::process::exit(rc);
    }

    if !atty_stdin() {
        let mut buf = String::new();
        if io::stdin().read_to_string(&mut buf).is_ok() && !buf.trim().is_empty() {
            let rc = chat_once(&base, &model, &system_prompt, &buf, api_key.as_deref());
            std::process::exit(rc);
        }
        usage();
        return;
    }

    println!("{}", VERSION);
    println!("Connected target: {}", base);
    println!("Model: {}", model);
    println!("Type /help for commands, /exit to quit.\n");
    let stdin = io::stdin();
    loop {
        print!("opencode> ");
        let _ = io::stdout().flush();
        let mut line = String::new();
        match stdin.lock().read_line(&mut line) {
            Ok(0) | Err(_) => { println!(); break; }
            Ok(_) => {}
        }
        let line = line.trim_end_matches(['\n','\r']).to_string();
        if line.is_empty() { continue; }
        match line.as_str() {
            "/exit"|"/quit" => break,
            "/help" => { usage(); }
            "/model" => { println!("Model: {}", model); }
            "/base" => { println!("Base: {}", base); }
            _ => {
                let rc = chat_once(&base, &model, &system_prompt, &line, api_key.as_deref());
                if rc != 0 { eprintln!("(request failed; you can continue chatting)"); }
            }
        }
    }
}

fn atty_stdin() -> bool {
    unsafe { libc_isatty(0) == 1 }
}

#[cfg(unix)]
extern "C" { fn isatty(fd: i32) -> i32; }
#[cfg(unix)]
fn libc_isatty(fd: i32) -> i32 { unsafe { isatty(fd) } }
#[cfg(not(unix))]
fn libc_isatty(_fd: i32) -> i32 { 0 }
