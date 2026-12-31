//! Keep editor-owned JSONC and its unrelated fields out of rollback storage.
use super::{Format, err, parse};
use ring::digest::{SHA256, digest};
use serde::{Deserialize, Serialize};
use std::{io, ops::Range};

pub(super) struct Entry {
    pub path: String,
    pub before: Option<String>,
    pub after: Option<String>,
}

#[derive(Serialize, Deserialize)]
pub(super) struct Receipt {
    #[serde(default)]
    pub complete: bool,
    pub entries: Vec<Stored>,
}

type Fingerprint = [u8; 32];

fn fingerprint(text: &str) -> Fingerprint {
    digest(&SHA256, text.as_bytes())
        .as_ref()
        .try_into()
        .unwrap()
}

// Record each splice as it happens. A diff between two final strings can
// include private fields and comments situated between separate edits.
#[derive(Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub(super) struct Edit {
    start: usize,
    inserted: usize,
    removed: String,
}

impl Edit {
    pub(super) fn replace(text: &mut String, range: Range<usize>, value: &str) -> Self {
        let edit = Self {
            start: range.start,
            inserted: value.len(),
            // The renderer edits punctuation and managed spans only. A
            // conflicting old value requires explicit per-field acceptance.
            removed: text[range.clone()].to_owned(),
        };
        text.replace_range(range, value);
        edit
    }
}

#[derive(Serialize, Deserialize)]
#[serde(untagged, deny_unknown_fields)]
pub(super) enum Stored {
    Jsonc {
        path: String,
        // Require an explicit null to remove a newly created file. Missing
        // metadata must not turn an existing "{}" into a deletion.
        #[serde(deserialize_with = "Deserialize::deserialize")]
        before: Option<Fingerprint>,
        after: Fingerprint,
        undo: Vec<Edit>,
    },
    // Also supports receipts written by older versions of setup.
    Snapshot {
        path: String,
        #[serde(deserialize_with = "Deserialize::deserialize")]
        before: Option<String>,
        after: String,
    },
}

impl Stored {
    pub(super) fn new(entry: &Entry, edits: Option<Vec<Edit>>) -> io::Result<Self> {
        let Some(after) = &entry.after else {
            return Err(err("missing planned settings"));
        };
        // The descriptor-anchored reader enforces the same limit on restore.
        if after.len() > 4 * 1024 * 1024 {
            return Err(err("settings exceed 4 MiB"));
        }
        Ok(match edits {
            Some(undo) => Self::Jsonc {
                path: entry.path.clone(),
                before: entry.before.as_deref().map(fingerprint),
                after: fingerprint(after),
                undo,
            },
            None => Self::Snapshot {
                path: entry.path.clone(),
                before: entry.before.clone(),
                after: after.clone(),
            },
        })
    }

    pub(super) fn path(&self) -> &str {
        match self {
            Self::Jsonc { path, .. } | Self::Snapshot { path, .. } => path,
        }
    }

    pub(super) fn validate(&self, format: Format, baseline: bool) -> io::Result<()> {
        match self {
            Self::Jsonc { undo, .. } => {
                if baseline || !matches!(format, Format::Jsonc) || undo.is_empty() {
                    return Err(err("invalid editor rollback receipt"));
                }
            }
            Self::Snapshot { before, after, .. } => {
                // Validate both sides even for an interrupted operation whose
                // file already matches the recorded original.
                for text in before.iter().chain([after]) {
                    if text.len() > 4 * 1024 * 1024 {
                        return Err(err("settings exceed 4 MiB"));
                    }
                    if !matches!(format, Format::Whole) {
                        parse(format, text).map_err(|_| err("invalid rollback snapshot"))?;
                    }
                }
            }
        }
        Ok(())
    }

    pub(super) fn matches_before(&self, text: Option<&str>) -> bool {
        match self {
            Self::Jsonc { before, .. } => text.map(fingerprint) == *before,
            Self::Snapshot { before, .. } => text == before.as_deref(),
        }
    }

    pub(super) fn matches_after(&self, text: Option<&str>) -> bool {
        match self {
            Self::Jsonc { after, .. } => text.map(fingerprint) == Some(*after),
            Self::Snapshot { after, .. } => text == Some(after.as_str()),
        }
    }

    // Validate all offsets and the exact reconstructed document before any
    // file is changed. Newly created documents were rendered from "{}".
    pub(super) fn restore(&self, current: Option<String>) -> io::Result<Entry> {
        let prior = match self {
            Self::Snapshot { before, .. } => before.clone(),
            Self::Jsonc { before, undo, .. } => {
                let invalid = || err("invalid editor rollback receipt");
                let mut text = current.clone().ok_or_else(invalid)?;
                for change in undo.iter().rev() {
                    let end = change
                        .start
                        .checked_add(change.inserted)
                        .ok_or_else(invalid)?;
                    let range = change.start..end;
                    text.get(range.clone()).ok_or_else(invalid)?;
                    text.replace_range(range, &change.removed);
                }
                if text.len() > 4 * 1024 * 1024
                    || fingerprint(&text) != before.unwrap_or_else(|| fingerprint("{}"))
                {
                    return Err(invalid());
                }
                parse(Format::Jsonc, &text)?;
                before.map(|_| text)
            }
        };
        Ok(Entry {
            path: self.path().to_owned(),
            before: current,
            after: prior,
        })
    }
}
