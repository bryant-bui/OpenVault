use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct LookalikeMatch {
    pub saved_domain: String,
    pub reason: String,
    pub distance: usize,
}

pub fn normalize_host(raw: &str) -> Option<String> {
    let mut s = raw.trim().to_lowercase();
    if s.is_empty() {
        return None;
    }
    if let Some(idx) = s.find("://") {
        s = s[idx + 3..].to_string();
    }
    if let Some(idx) = s.find(['/', '?', '#']) {
        s.truncate(idx);
    }
    if let Some(idx) = s.find(':') {
        s.truncate(idx);
    }
    if let Some(stripped) = s.strip_prefix("www.") {
        s = stripped.to_string();
    }
    if s.is_empty() || !s.contains('.') || s.chars().any(|c| c.is_whitespace()) {
        return None;
    }
    Some(s)
}

fn confusable_skeleton(domain: &str) -> String {
    domain
        .replace("rn", "m")
        .replace("vv", "w")
        .replace('0', "o")
        .replace('1', "l")
        .replace('l', "i")
}

fn levenshtein(a: &str, b: &str) -> usize {
    let a_chars: Vec<char> = a.chars().collect();
    let b_chars: Vec<char> = b.chars().collect();
    let n = a_chars.len();
    let m = b_chars.len();
    if n == 0 {
        return m;
    }
    if m == 0 {
        return n;
    }
    let mut prev: Vec<usize> = (0..=m).collect();
    let mut curr = vec![0usize; m + 1];
    for (i, &ca) in a_chars.iter().enumerate() {
        curr[0] = i + 1;
        for (j, &cb) in b_chars.iter().enumerate() {
            let cost = if ca == cb { 0 } else { 1 };
            curr[j + 1] = (curr[j] + 1).min(prev[j + 1] + 1).min(prev[j] + cost);
        }
        std::mem::swap(&mut prev, &mut curr);
    }
    prev[m]
}

fn domain_label(host: &str) -> &str {
    host.split('.').next().unwrap_or(host)
}

pub fn detect_lookalike_domain(
    current_host: &str,
    saved_domains: &[String],
) -> Option<LookalikeMatch> {
    let current = normalize_host(current_host)?;
    let mut normalized_saved: Vec<String> = saved_domains
        .iter()
        .filter_map(|d| normalize_host(d))
        .collect();
    normalized_saved.sort();
    normalized_saved.dedup();

    // Exact match or legitimate subdomain of a saved domain is safe.
    for saved in &normalized_saved {
        if current == *saved || current.ends_with(&format!(".{saved}")) {
            return None;
        }
    }

    // 1. Punycode IDN homograph check
    if current.split('.').any(|lbl| lbl.starts_with("xn--")) {
        if let Some(first) = normalized_saved.first() {
            return Some(LookalikeMatch {
                saved_domain: first.clone(),
                reason: "punycode_idn".to_string(),
                distance: 1,
            });
        }
    }

    let cur_skeleton = confusable_skeleton(&current);
    let cur_label = domain_label(&current);
    let cur_label_skel = confusable_skeleton(cur_label);

    for saved in &normalized_saved {
        // 2. Subdomain / prefix impersonation (e.g. github.com.evil-login.net)
        if current.contains(&format!("{saved}.")) || current.starts_with(&format!("{saved}-")) {
            return Some(LookalikeMatch {
                saved_domain: saved.clone(),
                reason: "subdomain_impersonation".to_string(),
                distance: 1,
            });
        }

        // 3. Confusable ASCII skeleton match (e.g. githuh.com / rnicrosoft.com / paypa1.com)
        let saved_skeleton = confusable_skeleton(saved);
        if cur_skeleton == saved_skeleton && current != *saved {
            return Some(LookalikeMatch {
                saved_domain: saved.clone(),
                reason: "confusable_homoglyph".to_string(),
                distance: 1,
            });
        }
        let saved_label = domain_label(saved);
        if cur_label_skel == confusable_skeleton(saved_label)
            && cur_label_skel.len() >= 4
            && current != *saved
        {
            return Some(LookalikeMatch {
                saved_domain: saved.clone(),
                reason: "confusable_homoglyph".to_string(),
                distance: 1,
            });
        }

        // 4. Edit distance typosquatting (<= 2 on host >= 5 chars)
        if current.len() >= 5 && saved.len() >= 5 {
            let dist = levenshtein(&current, saved);
            if dist > 0 && dist <= 2 {
                return Some(LookalikeMatch {
                    saved_domain: saved.clone(),
                    reason: "typosquatting".to_string(),
                    distance: dist,
                });
            }
        }
    }

    None
}
