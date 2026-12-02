use beatkeeper::BeatKeeper;
use log::{Logger, ScopedLogger};
use outputmodules::ModuleDefinition;
use binrw::BinRead;
use std::path::Path;
use std::{fs, rc::Rc};

mod offsets;
use offsets::RekordboxOffsets;

mod outputmodules;

mod beatkeeper;
mod config;
mod log;
mod utils;
mod memory;

const VERSION: &str = env!("CARGO_PKG_VERSION");

#[cfg(all(feature = "dev", not(target_os = "macos")))]
const LICENSE_SERVER: &str = "localhost:4000";
#[cfg(all(not(feature = "dev"), not(target_os = "macos")))]
const LICENSE_SERVER: &str = "3gg.se:4000";

#[cfg(feature = "dev")]
const REPO: &str = "DavidROnyx/rkbx-link-ui/refs/heads/main";
#[cfg(not(feature = "dev"))]
const REPO: &str = "DavidROnyx/rkbx-link-ui/refs/heads/main";

#[cfg(target_os = "windows")]
const OFFSETS_PATH: &str = "./data/offsets";
#[cfg(target_os = "macos")]
const OFFSETS_PATH: &str = "./data/offsets-macos";

#[cfg(target_os = "macos")]
const APPLICATION_VERSION_FILE: &str = "version_macos";
#[cfg(not(target_os = "macos"))]
const APPLICATION_VERSION_FILE: &str = "version_exe";

fn main() {
    #[cfg(target_os = "macos")]
    if handle_macos_utility_command() {
        return;
    }

    println!();
    println!("======================================================================");
    println!();
    println!("RKBX Link UI v{VERSION}");
    println!("Updates          https://github.com/DavidROnyx/rkbx-link-ui/releases/latest");
    println!("Repo and docs    https://github.com/DavidROnyx/rkbx-link-ui");
    println!("Based on grufkork/rkbx_link; not affiliated with AlphaTheta or Pioneer DJ.");
    println!();
    println!("======================================================================");
    println!();

    let logger = Rc::new(Logger::new(true));

    if let Err(e) = fs::create_dir("./data") {
        match e.kind() {
            std::io::ErrorKind::AlreadyExists => {} // Directory already exists, no problem
            _ => {
                logger.error("App", &format!("Failed to create data directory: {e}"));
                enter_to_exit();
                return;
            }
        }
    }

    let mut config = config::Config::read(ScopedLogger::new(&logger, "Config"));
    let yes_to_all = config.get_or_default("app.yes_to_all", false);

    let logger = Rc::new(Logger::new(config.get_or_default("app.debug", true)));
    config.logger = ScopedLogger::new(&logger, "Config");
    let applogger = ScopedLogger::new(&logger, "App");

    let modules = vec![
        ModuleDefinition::new(
            "link",
            "Ableton Link",
            outputmodules::abletonlink::AbletonLink::create,
        ),
        ModuleDefinition::new("osc", "OSC", outputmodules::osc::Osc::create),
		ModuleDefinition::new("sacn", "sACN", outputmodules::sacn::Sacn::create),
        ModuleDefinition::new("file", "File", outputmodules::file::File::create),
        ModuleDefinition::new(
            "setlist",
            "Setlist",
            outputmodules::setlist::Setlist::create,
        ),
        ModuleDefinition::new(
            "display",
            "Live Display",
            outputmodules::display::Display::create,
        ),
    ];

    let mut update = config.get_or_default("app.auto_update", true);
    if !Path::new(OFFSETS_PATH).exists() {
        applogger.err("No offset file found, updating...");
        update = true;
    }

    let license = config.get_or_default::<String>("app.licensekey", "evaluation".to_string());
    update_routine(&license, REPO, ScopedLogger::new(&logger, "Update"), update, yes_to_all);

    let offsets =
        match RekordboxOffsets::from_file(OFFSETS_PATH, ScopedLogger::new(&logger, "Parser")) {
            Ok(offsets) => offsets,
            Err(e) => {
                applogger.err(&format!("Failed to parse offsets: {e}"));
                applogger.err("Enable debug in config for details");
                enter_to_exit();
                return;
            }
        };

    let mut versions: Vec<String> = offsets.keys().map(|x| x.to_string()).collect();
    versions.sort();
    versions.reverse();

    applogger.info(&format!("Rekordbox versions available: {versions:?}"));

    let configured_version = if let Some(version) = config.get("keeper.rekordbox_version") {
        version
    } else {
        applogger.warn("No version specified in config, using latest version");
        versions[0].clone()
    };

    #[cfg(target_os = "macos")]
    let selected_version = {
        use crate::memory::macos_memory::MacMemory;
        if let Some(installation) = MacMemory::detect_rekordbox_installation() {
            let detected = installation.offsets_version;
            if let Some(version) = detected {
                if version != configured_version {
                    applogger.info(&format!(
                        "Detected Rekordbox {version}; overriding configured version {configured_version}"
                    ));
                }
                version
            } else {
                applogger.warn("Could not determine the installed Rekordbox version");
                configured_version
            }
        } else {
            applogger.warn("No Rekordbox application bundle detected");
            configured_version
        }
    };
    #[cfg(not(target_os = "macos"))]
    let selected_version = configured_version;

    applogger.info(&format!("Targeting Rekordbox version: {selected_version}"));

    let offset = if let Some(offset) = offsets.get(&selected_version) {
        offset
    } else {
        applogger.err(&format!(
            "Offsets for Rekordbox version {selected_version} not available"
        ));
        enter_to_exit();
        return;
    };

    BeatKeeper::start(
        offset.clone(),
        modules,
        config,
        ScopedLogger::new(&logger, "BeatKeeper"),
    );
}

#[cfg(target_os = "macos")]
fn handle_macos_utility_command() -> bool {
    use crate::memory::macos_memory::MacMemory;

    let args: Vec<String> = std::env::args().collect();
    match args.get(1).map(String::as_str) {
        Some("--probe-rekordbox") => {
            if let Some(installation) = MacMemory::detect_rekordbox_installation() {
                println!(
                    "RKBX_PROBE\t{}\t{}\t{}\t{}",
                    installation.app_path.display(),
                    installation.version.as_deref().unwrap_or("unknown"),
                    installation.signed,
                    installation.get_task_allow,
                );
            } else {
                println!("RKBX_PROBE\tnot_found\tunknown\tfalse\tfalse");
            }
            true
        }
        Some("--inspect-known-layout") => {
            use binrw::BinRead;
            use std::io::Cursor;
            let (Some(offsets_path), Some(version)) = (args.get(2), args.get(3)) else {
                eprintln!("Usage: rkbx_link --inspect-known-layout <offsets-file> <version>");
                std::process::exit(2);
            };
            let logger = Rc::new(Logger::new(false));
            let offsets = RekordboxOffsets::from_file(
                offsets_path,
                ScopedLogger::new(&logger, "Layout reference"),
            ).ok().and_then(|mut entries| entries.remove(version)).unwrap_or_else(|| {
                eprintln!("No configured offsets for Rekordbox {version}");
                std::process::exit(1);
            });
            match MacMemory::new() {
                Ok(memory) => {
                    let resolve = |pointer: &memory::Pointer| -> Option<usize> {
                        let mut address = memory.base_address;
                        for offset in &pointer.offsets {
                            let bytes = memory.read_bytes(address.saturating_add(*offset), 8).ok()?;
                            address = usize::from_ne_bytes(bytes.as_slice().try_into().ok()?);
                        }
                        Some(address.saturating_add(pointer.final_offset))
                    };
                    for deck in 0..offsets.current_bpm.len() {
                        let Some(bpm_address) = resolve(&offsets.current_bpm[deck]) else { continue };
                        let Some(position_address) = resolve(&offsets.sample_position[deck]) else { continue };
                        let Some(track_address) = resolve(&offsets.track_info[deck]) else { continue };
                        let Some(anlz_address) = resolve(&offsets.anlz_path[deck]) else { continue };
                        let bpm = memory.read_bytes(bpm_address, 4).ok()
                            .and_then(|bytes| <[u8; 4]>::try_from(bytes).ok())
                            .map(f32::from_ne_bytes).unwrap_or(f32::NAN);
                        let position = memory.read_bytes(position_address, 8).ok()
                            .and_then(|bytes| <[u8; 8]>::try_from(bytes).ok())
                            .map(i64::from_ne_bytes).unwrap_or_default();
                        let read_text = |address: usize, length: usize| -> String {
                            let bytes = memory.read_bytes(address, length).unwrap_or_default();
                            let end = bytes.iter().position(|byte| *byte == 0).unwrap_or(bytes.len());
                            String::from_utf8_lossy(&bytes[..end])
                                .replace('\t', "\\t").replace('\r', "\\r").replace('\n', "\\n")
                        };
                        let track_text = read_text(track_address, 200);
                        let anlz_text = read_text(anlz_address, 500);
                        let anlz_path = anlz_text.replace("\\t", "\t").replace("\\r", "\r").replace("\\n", "\n");
                        let dat_bytes = std::fs::read(&anlz_path).ok();
                        let dat_exists = dat_bytes.is_some();
                        let mut dat_parsed = false;
                        let mut beat_count = 0usize;
                        if let Some(bytes) = dat_bytes {
                            if let Ok(anlz) = rekordcrate::anlz::ANLZ::read(&mut Cursor::new(bytes)) {
                                dat_parsed = true;
                                beat_count = anlz.sections.into_iter().find_map(|section| match section.content {
                                    rekordcrate::anlz::Content::BeatGrid(grid) => Some(grid.beats.len()),
                                    _ => None,
                                }).unwrap_or_default();
                            }
                        }
                        let ext_path = anlz_path.replace(".DAT", ".EXT");
                        let ext_bytes = std::fs::read(&ext_path).ok();
                        let ext_exists = ext_bytes.is_some();
                        let mut ext_parsed = false;
                        let mut phrase_count = 0usize;
                        if let Some(bytes) = ext_bytes {
                            if let Ok(anlz) = rekordcrate::anlz::ANLZ::read(&mut Cursor::new(bytes)) {
                                ext_parsed = true;
                                phrase_count = anlz.sections.into_iter().find_map(|section| match section.content {
                                    rekordcrate::anlz::Content::SongStructure(structure) => Some(structure.data.phrases.len()),
                                    _ => None,
                                }).unwrap_or_default();
                            }
                        }
                        println!(
                            "RKBX_LAYOUT\tdeck={}\tbpm_address=0x{bpm_address:X}\tbpm={bpm}\tposition_address=0x{position_address:X}\tposition={position}\tbpm_minus_position=0x{:X}\ttrack_address=0x{track_address:X}\ttrack={track_text}\tanlz_address=0x{anlz_address:X}\tanlz={anlz_text}\tdat_exists={dat_exists}\tdat_parsed={dat_parsed}\tbeats={beat_count}\text_exists={ext_exists}\text_parsed={ext_parsed}\tphrases={phrase_count}",
                            deck + 1,
                            bpm_address.abs_diff(position_address),
                        );
                    }
                }
                Err(error) => {
                    eprintln!("Known-layout inspection failed: {}", error.detail.unwrap_or_default());
                    std::process::exit(1);
                }
            }
            true
        }
        Some("--validate-offset-template") => {
            use binrw::BinRead;
            use std::io::Cursor;
            let (Some(offsets_path), Some(source_version)) = (args.get(2), args.get(3)) else {
                eprintln!("Usage: rkbx_link --validate-offset-template <offsets-file> <source-version>");
                std::process::exit(2);
            };
            let logger = Rc::new(Logger::new(false));
            let template = RekordboxOffsets::from_file(
                offsets_path,
                ScopedLogger::new(&logger, "Offset template"),
            ).ok().and_then(|mut entries| entries.remove(source_version)).unwrap_or_else(|| {
                eprintln!("No offset template for Rekordbox {source_version}");
                std::process::exit(1);
            });
            match MacMemory::new() {
                Ok(memory) => {
                    let resolve = |pointer: &memory::Pointer| -> Option<usize> {
                        let mut address = memory.base_address;
                        for offset in &pointer.offsets {
                            let bytes = memory.read_bytes(address.saturating_add(*offset), 8).ok()?;
                            address = usize::from_ne_bytes(bytes.as_slice().try_into().ok()?);
                        }
                        Some(address.saturating_add(pointer.final_offset))
                    };
                    let path_text = |pointer: &memory::Pointer| -> String {
                        pointer.offsets.iter().chain(std::iter::once(&pointer.final_offset))
                            .map(|value| format!("{value:X}"))
                            .collect::<Vec<_>>().join(" ")
                    };
                    let emit = |field: &str, deck: usize, pointer: &memory::Pointer, address: Option<usize>, value: String, valid: bool| {
                        println!(
                            "RKBX_TEMPLATE_FIELD\tfield={field}\tdeck={deck}\tpath={}\taddress={}\tvalue={}\tstatus={}",
                            path_text(pointer),
                            address.map(|item| format!("0x{item:X}")).unwrap_or_else(|| "unreadable".into()),
                            value.replace('\t', "\\t").replace('\r', "\\r").replace('\n', "\\n"),
                            if valid { "candidate" } else { "rejected" },
                        );
                    };

                    let master_address = resolve(&template.masterdeck_index);
                    let master_value = master_address.and_then(|address| memory.read_bytes(address, 1).ok())
                        .and_then(|bytes| bytes.first().copied());
                    emit("master_index", 0, &template.masterdeck_index, master_address,
                         master_value.map(|value| value.to_string()).unwrap_or_default(),
                         master_value.is_some_and(|value| value <= 3));

                    for deck in 0..template.current_bpm.len() {
                        let bpm_address = resolve(&template.current_bpm[deck]);
                        let bpm = bpm_address.and_then(|address| memory.read_bytes(address, 4).ok())
                            .and_then(|bytes| <[u8; 4]>::try_from(bytes).ok()).map(f32::from_ne_bytes);
                        emit("current_bpm", deck + 1, &template.current_bpm[deck], bpm_address,
                             bpm.map(|value| value.to_string()).unwrap_or_default(),
                             bpm.is_some_and(|value| value.is_finite() && (30.0..=300.0).contains(&value)));

                        let position_address = resolve(&template.sample_position[deck]);
                        let position = position_address.and_then(|address| memory.read_bytes(address, 8).ok())
                            .and_then(|bytes| <[u8; 8]>::try_from(bytes).ok()).map(i64::from_ne_bytes);
                        emit("sample_position", deck + 1, &template.sample_position[deck], position_address,
                             position.map(|value| value.to_string()).unwrap_or_default(),
                             position.is_some_and(|value| value >= 0));

                        let read_text = |pointer: &memory::Pointer, length: usize| -> (Option<usize>, String) {
                            let address = resolve(pointer);
                            let bytes = address.and_then(|item| memory.read_bytes(item, length).ok()).unwrap_or_default();
                            let end = bytes.iter().position(|byte| *byte == 0).unwrap_or(bytes.len());
                            (address, String::from_utf8_lossy(&bytes[..end]).into_owned())
                        };
                        let (track_address, track) = read_text(&template.track_info[deck], 200);
                        let track_valid = !track.is_empty() && (track.contains("Title:") || track.lines().count() >= 2);
                        emit("track_info", deck + 1, &template.track_info[deck], track_address, track, track_valid);

                        let (anlz_address, anlz) = read_text(&template.anlz_path[deck], 500);
                        let dat_bytes = std::fs::read(&anlz).ok();
                        let (dat_parsed, beat_count) = dat_bytes
                            .and_then(|bytes| rekordcrate::anlz::ANLZ::read(&mut Cursor::new(bytes)).ok())
                            .map(|parsed| {
                                let beats = parsed.sections.into_iter().find_map(|section| match section.content {
                                    rekordcrate::anlz::Content::BeatGrid(grid) => Some(grid.beats.len()),
                                    _ => None,
                                }).unwrap_or_default();
                                (true, beats)
                            }).unwrap_or((false, 0));
                        let ext_path = anlz.replace(".DAT", ".EXT");
                        let ext_bytes = std::fs::read(&ext_path).ok();
                        let (ext_parsed, phrase_count) = ext_bytes
                            .and_then(|bytes| rekordcrate::anlz::ANLZ::read(&mut Cursor::new(bytes)).ok())
                            .map(|parsed| {
                                let phrases = parsed.sections.into_iter().find_map(|section| match section.content {
                                    rekordcrate::anlz::Content::SongStructure(structure) => Some(structure.data.phrases.len()),
                                    _ => None,
                                }).unwrap_or_default();
                                (true, phrases)
                            }).unwrap_or((false, 0));
                        let anlz_value = format!(
                            "{anlz} | DAT parsed={dat_parsed} beats={beat_count} | EXT parsed={ext_parsed} phrases={phrase_count}"
                        );
                        let anlz_valid = anlz.ends_with(".DAT") && dat_parsed && beat_count > 0
                            && ext_parsed && phrase_count > 0;
                        emit("anlz_path", deck + 1, &template.anlz_path[deck], anlz_address, anlz_value, anlz_valid);
                    }
                    println!("RKBX_TEMPLATE_COMPLETE\tsource={source_version}");
                }
                Err(error) => {
                    eprintln!("Offset-template validation failed: {}", error.detail.unwrap_or_default());
                    std::process::exit(1);
                }
            }
            true
        }
        Some("--validate-discovered-decks") => {
            let (Some(offsets_path), Some(source_version)) = (args.get(2), args.get(3)) else {
                eprintln!("Usage: rkbx_link --validate-discovered-decks <offsets-file> <source-version> <deck1-bpm-address> ... <deck4-bpm-address>");
                std::process::exit(2);
            };
            let bpm_addresses: Vec<usize> = args.iter().skip(4).take(4)
                .filter_map(|value| usize::from_str_radix(value.trim_start_matches("0x"), 16).ok())
                .collect();
            if bpm_addresses.len() != 4 {
                eprintln!("Exactly four discovered deck BPM addresses are required");
                std::process::exit(2);
            }
            let logger = Rc::new(Logger::new(false));
            let template = RekordboxOffsets::from_file(
                offsets_path,
                ScopedLogger::new(&logger, "Discovered-address template"),
            ).ok().and_then(|mut entries| entries.remove(source_version)).unwrap_or_else(|| {
                eprintln!("No offset template for Rekordbox {source_version}");
                std::process::exit(1);
            });
            match MacMemory::new() {
                Ok(memory) => {
                    println!("RKBX_TEMPLATE_FIELD\tfield=master_index\tdeck=0\tpath=requires-new-root\taddress=not_discovered\tvalue=New Master-index root required\tstatus=rejected");
                    for (deck, bpm_address) in bpm_addresses.into_iter().enumerate() {
                        let bpm = memory.read_bytes(bpm_address, 4).ok()
                            .and_then(|bytes| <[u8; 4]>::try_from(bytes).ok()).map(f32::from_ne_bytes);
                        let bpm_valid = bpm.is_some_and(|value| value.is_finite() && (30.0..=300.0).contains(&value));
                        println!(
                            "RKBX_TEMPLATE_FIELD\tfield=current_bpm\tdeck={}\tpath=discovered-direct\taddress=0x{bpm_address:X}\tvalue={}\tstatus={}",
                            deck + 1,
                            bpm.map(|value| value.to_string()).unwrap_or_default(),
                            if bpm_valid { "candidate" } else { "rejected" },
                        );

                        let bpm_final = template.current_bpm.get(deck).map(|pointer| pointer.final_offset).unwrap_or_default();
                        let position_final = template.sample_position.get(deck).map(|pointer| pointer.final_offset).unwrap_or_default();
                        let delta = bpm_final.saturating_sub(position_final);
                        let position_address = bpm_address.saturating_sub(delta);
                        let position = memory.read_bytes(position_address, 8).ok()
                            .and_then(|bytes| <[u8; 8]>::try_from(bytes).ok()).map(i64::from_ne_bytes);
                        let position_valid = delta > 0 && position.is_some_and(|value| value >= 0);
                        println!(
                            "RKBX_TEMPLATE_FIELD\tfield=sample_position\tdeck={}\tpath=discovered-bpm-minus-0x{delta:X}\taddress=0x{position_address:X}\tvalue={}\tstatus={}",
                            deck + 1,
                            position.map(|value| value.to_string()).unwrap_or_default(),
                            if position_valid { "candidate" } else { "rejected" },
                        );
                        println!("RKBX_TEMPLATE_FIELD\tfield=track_info\tdeck={}\tpath=requires-new-root\taddress=not_discovered\tvalue=New TrackInfo root required\tstatus=rejected", deck + 1);
                        println!("RKBX_TEMPLATE_FIELD\tfield=anlz_path\tdeck={}\tpath=requires-new-root\taddress=not_discovered\tvalue=New ANLZ root required\tstatus=rejected", deck + 1);
                    }
                    println!("RKBX_TEMPLATE_COMPLETE\tsource={source_version}\tmode=discovered-addresses");
                }
                Err(error) => {
                    eprintln!("Discovered-address validation failed: {}", error.detail.unwrap_or_default());
                    std::process::exit(1);
                }
            }
            true
        }
        Some("--validate-common-layout-anchor") => {
            let (Some(offsets_path), Some(source_version), Some(root), Some(selector_index), Some(path_offsets)) = (
                args.get(2), args.get(3),
                args.get(4).and_then(|value| usize::from_str_radix(value.trim_start_matches("root+0x").trim_start_matches("0x"), 16).ok()),
                args.get(5).and_then(|value| value.parse::<usize>().ok()),
                args.get(6).map(|value| value.split_whitespace().filter_map(|offset| usize::from_str_radix(offset, 16).ok()).collect::<Vec<_>>())
            ) else {
                eprintln!("Usage: rkbx_link --validate-common-layout-anchor <offsets-file> <source-version> <root-offset> <selector-index> <hex-offsets>");
                std::process::exit(2);
            };
            if path_offsets.is_empty() || selector_index >= path_offsets.len() - 1 {
                eprintln!("The complete common-deck path is invalid"); std::process::exit(2);
            }
            let master_bpm_root = args.get(7).and_then(|value| usize::from_str_radix(value.trim_start_matches("root+0x").trim_start_matches("0x"), 16).ok());
            let master_bpm_offsets = args.get(8).map(|value| value.split_whitespace().filter_map(|offset| usize::from_str_radix(offset, 16).ok()).collect::<Vec<_>>());
            let master_index_root = args.get(9).and_then(|value| usize::from_str_radix(value.trim_start_matches("root+0x").trim_start_matches("0x"), 16).ok());
            let master_index_offsets = args.get(10).map(|value| value.split_whitespace().filter_map(|offset| usize::from_str_radix(offset, 16).ok()).collect::<Vec<_>>());
            let logger = Rc::new(Logger::new(false));
            let template = RekordboxOffsets::from_file(offsets_path, ScopedLogger::new(&logger, "Common-root template"))
                .ok().and_then(|mut entries| entries.remove(source_version)).unwrap_or_else(|| {
                    eprintln!("No offset template for Rekordbox {source_version}"); std::process::exit(1);
                });
            match MacMemory::new() {
                Ok(memory) => {
                    let read_ptr = |address: usize| -> Option<usize> {
                        memory.read_bytes(address, 8).ok().and_then(|bytes| <[u8; 8]>::try_from(bytes).ok()).map(usize::from_ne_bytes)
                    };
                    let resolve_address = |offsets: &[usize]| -> Option<usize> {
                        let mut address = read_ptr(memory.base_address + root)?;
                        for offset in &offsets[..offsets.len() - 1] { address = read_ptr(address.saturating_add(*offset))?; }
                        Some(address.saturating_add(offsets[offsets.len() - 1]))
                    };
                    let resolve_from_root = |path_root: usize, offsets: &[usize]| -> Option<usize> {
                        if offsets.is_empty() { return None; }
                        let mut address = read_ptr(memory.base_address + path_root)?;
                        for offset in &offsets[..offsets.len() - 1] { address = read_ptr(address.saturating_add(*offset))?; }
                        Some(address.saturating_add(offsets[offsets.len() - 1]))
                    };
                    if let (Some(master_root), Some(master_offsets)) = (master_bpm_root, master_bpm_offsets.as_ref()) {
                        let master_bpm_address = resolve_from_root(master_root, master_offsets);
                        let master_bpm = master_bpm_address.and_then(|address| memory.read_bytes(address, 4).ok())
                            .and_then(|bytes| <[u8; 4]>::try_from(bytes).ok()).map(f32::from_ne_bytes);
                        println!("RKBX_MASTER_BPM_REFERENCE\tpath={:X} {}\taddress={}\tvalue={}\tstatus={}", master_root,
                            master_offsets.iter().map(|offset| format!("{offset:X}")).collect::<Vec<_>>().join(" "),
                            master_bpm_address.map(|address| format!("0x{address:X}")).unwrap_or_else(|| "unreadable".into()),
                            master_bpm.map(|value| value.to_string()).unwrap_or_default(),
                            if master_bpm.is_some_and(|value| value.is_finite() && (30.0..=300.0).contains(&value)) { "candidate" } else { "rejected" });
                    } else {
                        println!("RKBX_MASTER_BPM_REFERENCE\tpath=missing\taddress=not_discovered\tvalue=\tstatus=rejected");
                    }
                    if let (Some(index_root), Some(index_offsets)) = (master_index_root, master_index_offsets.as_ref()) {
                        let master_address = resolve_from_root(index_root, index_offsets);
                        let master_value = master_address.and_then(|address| memory.read_bytes(address, 1).ok()).and_then(|bytes| bytes.first().copied());
                        println!("RKBX_TEMPLATE_FIELD\tfield=master_index\tdeck=0\tpath={:X} {}\taddress={}\tvalue={}\tstatus={}", index_root,
                            index_offsets.iter().map(|offset| format!("{offset:X}")).collect::<Vec<_>>().join(" "),
                            master_address.map(|address| format!("0x{address:X}")).unwrap_or_else(|| "unreadable".into()),
                            master_value.map(|value| value.to_string()).unwrap_or_default(),
                            if master_value.is_some_and(|value| value <= 3) { "candidate" } else { "rejected" });
                    } else {
                        println!("RKBX_TEMPLATE_FIELD\tfield=master_index\tdeck=0\tpath=not-yet-stable\taddress=not_discovered\tvalue=Stable Master Index pointer path required\tstatus=rejected");
                    }
                    for (deck, selector) in [0usize, 0x8, 0x10, 0x18].into_iter().enumerate() {
                        let mut deck_path = path_offsets.clone();
                        deck_path[selector_index] = selector;
                        let bpm_address = resolve_address(&deck_path);
                        let bpm = bpm_address.and_then(|address| memory.read_bytes(address, 4).ok())
                            .and_then(|bytes| <[u8; 4]>::try_from(bytes).ok()).map(f32::from_ne_bytes);
                        let bpm_valid = bpm.is_some_and(|value| value.is_finite() && (30.0..=300.0).contains(&value));
                        println!("RKBX_TEMPLATE_FIELD\tfield=current_bpm\tdeck={}\tpath={:X} {}\taddress={}\tvalue={}\tstatus={}",
                            deck + 1, root, deck_path.iter().map(|offset| format!("{offset:X}")).collect::<Vec<_>>().join(" "),
                            bpm_address.map(|address| format!("0x{address:X}")).unwrap_or_else(|| "unreadable".into()),
                            bpm.map(|value| value.to_string()).unwrap_or_default(), if bpm_valid { "candidate" } else { "rejected" });
                        let bpm_final = template.current_bpm.get(deck).map(|pointer| pointer.final_offset).unwrap_or(0x188);
                        let position_final = template.sample_position.get(deck).map(|pointer| pointer.final_offset).unwrap_or(0x120);
                        let delta = bpm_final.saturating_sub(position_final);
                        let position_address = bpm_address.map(|address| address.saturating_sub(delta));
                        let position = position_address.and_then(|address| memory.read_bytes(address, 8).ok())
                            .and_then(|bytes| <[u8; 8]>::try_from(bytes).ok()).map(i64::from_ne_bytes);
                        let position_valid = position.is_some_and(|value| value >= 0);
                        let mut position_path = deck_path.clone();
                        if let Some(final_offset) = position_path.last_mut() { *final_offset = position_final; }
                        println!("RKBX_TEMPLATE_FIELD\tfield=sample_position\tdeck={}\tpath={:X} {}\taddress={}\tvalue={}\tstatus={}",
                            deck + 1, root, position_path.iter().map(|offset| format!("{offset:X}")).collect::<Vec<_>>().join(" "),
                            position_address.map(|address| format!("0x{address:X}")).unwrap_or_else(|| "unreadable".into()),
                            position.map(|value| value.to_string()).unwrap_or_default(), if position_valid { "candidate" } else { "rejected" });
                        if let Some(track_pointer) = template.track_info.get(deck) {
                            let mut track_path: Vec<usize> = track_pointer.offsets.iter().skip(1).copied().collect();
                            track_path.push(track_pointer.final_offset);
                            if !track_path.is_empty() { track_path[0] = selector; }
                            let track_address = resolve_address(&track_path);
                            let track_bytes = track_address.and_then(|address| memory.read_bytes(address, 240).ok()).unwrap_or_default();
                            let track_end = track_bytes.iter().position(|byte| *byte == 0).unwrap_or(track_bytes.len());
                            let track = String::from_utf8_lossy(&track_bytes[..track_end]).into_owned();
                            let track_valid = !track.is_empty() && (track.contains("Title:") || track.lines().count() >= 2);
                            let safe_track = track.replace('\t', "\\t").replace('\r', "\\r").replace('\n', "\\n");
                            println!("RKBX_TEMPLATE_FIELD\tfield=track_info\tdeck={}\tpath={:X} {}\taddress={}\tvalue={}\tstatus={}",
                                deck + 1, root, track_path.iter().map(|offset| format!("{offset:X}")).collect::<Vec<_>>().join(" "),
                                track_address.map(|address| format!("0x{address:X}")).unwrap_or_else(|| "unreadable".into()),
                                safe_track, if track_valid { "candidate" } else { "rejected" });
                        } else {
                            println!("RKBX_TEMPLATE_FIELD\tfield=track_info\tdeck={}\tpath=missing-template\taddress=not_discovered\tvalue=No TrackInfo reference path\tstatus=rejected", deck + 1);
                        }
                        println!("RKBX_TEMPLATE_FIELD\tfield=anlz_path\tdeck={}\tpath=requires-new-root\taddress=not_discovered\tvalue=New ANLZ root required\tstatus=rejected", deck + 1);
                    }
                    println!("RKBX_TEMPLATE_COMPLETE\tsource={source_version}\tmode=common-root-anchor");
                }
                Err(error) => { eprintln!("Common-layout validation failed: {}", error.detail.unwrap_or_default()); std::process::exit(1); }
            }
            true
        }
        Some("--test-relative-master-index") => {
            let (Some(offsets_path), Some(source_version), Some(master_bpm_root), Some(expected)) = (
                args.get(2), args.get(3),
                args.get(4).and_then(|value| usize::from_str_radix(value.trim_start_matches("root+0x").trim_start_matches("0x"), 16).ok()),
                args.get(5).and_then(|value| value.parse::<u8>().ok())
            ) else {
                eprintln!("Usage: rkbx_link --test-relative-master-index <offsets-file> <source-version> <new-master-bpm-root> <expected-0..3>");
                std::process::exit(2);
            };
            let logger = Rc::new(Logger::new(false));
            let template = RekordboxOffsets::from_file(offsets_path, ScopedLogger::new(&logger, "Relative Master Index"))
                .ok().and_then(|mut entries| entries.remove(source_version)).unwrap_or_else(|| {
                    eprintln!("No offset template for Rekordbox {source_version}"); std::process::exit(1);
                });
            let Some(_) = template.masterdeck_index.offsets.first().copied() else {
                eprintln!("The source template has no Master Index root"); std::process::exit(1);
            };
            // User-approved adaptation: retain the live-validated Master BPM
            // root exactly and test only the previous version's internal
            // Master Index offsets beneath that root. No root delta is inferred.
            let candidate_root = master_bpm_root;
            match MacMemory::new() {
                Ok(memory) => {
                    let mut offsets = template.masterdeck_index.offsets.clone(); offsets[0] = candidate_root;
                    let mut address = memory.base_address;
                    let mut readable = true;
                    for offset in &offsets {
                        let Some(next) = memory.read_bytes(address.saturating_add(*offset), 8).ok()
                            .and_then(|bytes| <[u8; 8]>::try_from(bytes).ok()).map(usize::from_ne_bytes) else { readable = false; break };
                        address = next;
                    }
                    let final_address = address.saturating_add(template.masterdeck_index.final_offset);
                    let value = readable.then(|| memory.read_bytes(final_address, 1).ok().and_then(|bytes| bytes.first().copied())).flatten();
                    println!("RKBX_RELATIVE_MASTER\troot=root+0x{candidate_root:X}\tpath={}\taddress={}\tvalue={}\texpected={expected}\tmatch={}",
                        offsets.iter().skip(1).chain(std::iter::once(&template.masterdeck_index.final_offset)).map(|v| format!("{v:X}")).collect::<Vec<_>>().join(" "),
                        value.map(|_| format!("0x{final_address:X}")).unwrap_or_else(|| "unreadable".into()),
                        value.map(|v| v.to_string()).unwrap_or_default(), value == Some(expected));
                    if value != Some(expected) { std::process::exit(1); }
                }
                Err(error) => { eprintln!("Relative Master Index test failed: {}", error.detail.unwrap_or_default()); std::process::exit(1); }
            }
            true
        }
        Some("--scan-exact-text") => {
            use std::io::{BufWriter, Write};
            let (Some(text), Some(output_path)) = (args.get(2), args.get(3)) else {
                eprintln!("Usage: rkbx_link --scan-exact-text <text> <output-file>");
                std::process::exit(2);
            };
            if text.is_empty() {
                eprintln!("The exact text must not be empty");
                std::process::exit(2);
            }
            match MacMemory::new().and_then(|memory| memory.scan_exact_bytes(text.as_bytes())) {
                Ok(addresses) => {
                    let file = std::fs::File::create(output_path).unwrap_or_else(|error| {
                        eprintln!("Unable to create {output_path}: {error}"); std::process::exit(1);
                    });
                    let mut output = BufWriter::new(file);
                    for address in &addresses { writeln!(output, "0x{address:X}").unwrap(); }
                    output.flush().unwrap();
                    println!("RKBX_TEXT_SCAN\tcount={}\tfile={output_path}", addresses.len());
                }
                Err(error) => {
                    eprintln!("Exact-text scan failed: {}", error.detail.unwrap_or_default());
                    std::process::exit(1);
                }
            }
            true
        }
        Some("--scan-trackinfo-structures") => {
            use std::io::{BufWriter, Write};
            let Some(output_path)=args.get(2) else{eprintln!("Usage: rkbx_link --scan-trackinfo-structures <output-file>");std::process::exit(2)};
            match MacMemory::new(){Ok(memory)=>{
                let addresses=memory.scan_exact_bytes(b"Title: ").unwrap_or_default();
                let mut output=BufWriter::new(std::fs::File::create(output_path).unwrap_or_else(|e|{eprintln!("{e}");std::process::exit(1)}));
                let mut valid=0usize;
                for address in addresses{let Some(text)=memory.read_c_string(address,240)else{continue};let lines:Vec<&str>=text.lines().take(3).collect();
                    if lines.len()>=2&&lines[0].starts_with("Title: ")&&lines.iter().all(|line|line.contains(": ")){let safe=text.replace('\t',"\\t").replace('\r',"\\r").replace('\n',"\\n");writeln!(output,"0x{address:X}\t{safe}").unwrap();valid+=1;}
                }output.flush().unwrap();println!("RKBX_TRACKINFO_SCAN\tcount={valid}\tfile={output_path}");if valid==0{std::process::exit(1)}
            }Err(error)=>{eprintln!("TrackInfo structure scan failed: {}",error.detail.unwrap_or_default());std::process::exit(1)}}true
        }
        Some("--discover-trackinfo-from-deck-objects") => {
            use std::collections::HashSet;
            use std::io::{BufWriter, Write};
            let Some(root) = args.get(2).and_then(|value| usize::from_str_radix(
                value.trim_start_matches("root+0x").trim_start_matches("0x"), 16
            ).ok()) else {
                eprintln!("Usage: rkbx_link --discover-trackinfo-from-deck-objects <root-offset> <output-file>");
                std::process::exit(2);
            };
            let Some(output_path) = args.get(3) else {
                eprintln!("Usage: rkbx_link --discover-trackinfo-from-deck-objects <root-offset> <output-file>");
                std::process::exit(2);
            };
            match MacMemory::new() {
                Ok(memory) => {
                    let read_pointer = |address: usize| memory.read_bytes(address, 8).ok()
                        .and_then(|bytes| <[u8; 8]>::try_from(bytes).ok())
                        .map(usize::from_ne_bytes);
                    let regions: Vec<(usize, usize)> = memory.memory_regions().unwrap_or_default()
                        .into_iter().filter(|region| region.readable)
                        .map(|region| (region.address, region.address.saturating_add(region.size))).collect();
                    let readable = |address: usize| regions.iter().any(|(start, end)| address >= *start && address < *end);
                    let valid_trackinfo = |address: usize| -> Option<String> {
                        let value = memory.read_c_string(address, 240)?;
                        let lines: Vec<&str> = value.lines().take(3).collect();
                        (lines.len() >= 2 && lines[0].starts_with("Title: ") && lines.iter().all(|line| line.contains(": "))).then_some(value)
                    };
                    let Some(deck_table) = read_pointer(memory.base_address.saturating_add(root)) else {
                        eprintln!("The confirmed deck root is unreadable"); std::process::exit(1);
                    };
                    let selectors = [0usize, 8, 0x10, 0x18];
                    let deck_objects: Vec<usize> = selectors.iter().filter_map(|selector| read_pointer(deck_table.saturating_add(*selector))).collect();
                    if deck_objects.len() != 4 { eprintln!("The confirmed root did not resolve four deck objects"); std::process::exit(1); }

                    // Explore only Deck 1. Each state is one independently
                    // observed downward pointer branch; cycles at the same
                    // depth are suppressed without consulting old offsets.
                    let mut frontier = vec![(deck_objects[0], Vec::<usize>::new())];
                    let mut seen = HashSet::from([(deck_objects[0], 0usize)]);
                    let mut deck1_paths: Vec<Vec<usize>> = Vec::new();
                    const POINTER_DEPTH: usize = 5;
                    for depth in 1..=POINTER_DEPTH {
                        let mut next = Vec::new();
                        for (object, path) in frontier {
                            let Ok(bytes) = memory.read_bytes(object, 4096) else { continue };
                            for (index, raw) in bytes.chunks_exact(8).enumerate() {
                                let field_offset = index * 8;
                                let pointer = usize::from_ne_bytes(raw.try_into().unwrap());
                                if !readable(pointer) { continue; }
                                if let Ok(prefix) = memory.read_bytes(pointer, 40) {
                                    for final_offset in 0..=32usize {
                                        if prefix.get(final_offset..final_offset + 7) == Some(b"Title: ")
                                            && valid_trackinfo(pointer.saturating_add(final_offset)).is_some() {
                                            let mut candidate = vec![selectors[0]];
                                            candidate.extend_from_slice(&path);
                                            candidate.push(field_offset);
                                            candidate.push(final_offset);
                                            deck1_paths.push(candidate);
                                        }
                                    }
                                }
                                if depth < POINTER_DEPTH && seen.insert((pointer, depth)) {
                                    let mut child_path = path.clone(); child_path.push(field_offset);
                                    next.push((pointer, child_path));
                                }
                            }
                        }
                        println!("RKBX_TRACKINFO_FORWARD_STAGE\tdepth={depth}\tstates={}\tdeck1_candidates={}", next.len(), deck1_paths.len());
                        frontier = next;
                    }
                    deck1_paths.sort_by_key(|path| (path.len(), path.iter().sum::<usize>()));
                    deck1_paths.dedup();

                    let resolve = |deck_object: usize, offsets: &[usize]| -> Option<(usize, String)> {
                        if offsets.len() < 2 { return None; }
                        let mut address = deck_object;
                        for offset in &offsets[..offsets.len() - 1] { address = read_pointer(address.saturating_add(*offset))?; }
                        let final_address = address.saturating_add(offsets[offsets.len() - 1]);
                        valid_trackinfo(final_address).map(|value| (final_address, value))
                    };
                    let mut all_paths: Vec<(usize, Vec<usize>, usize, String)> = Vec::new();
                    for deck1_path in deck1_paths {
                        let inner = &deck1_path[1..];
                        let Some((address, value)) = resolve(deck_objects[0], inner) else { continue };
                        all_paths.push((1, deck1_path.clone(), address, value.clone()));
                        for deck in 1..4 {
                            let mut matches: Vec<(Vec<usize>, usize, String)> = Vec::new();
                            if let Some((candidate_address, candidate_value)) = resolve(deck_objects[deck], inner) {
                                let mut path = deck1_path.clone(); path[0] = selectors[deck];
                                matches.push((path, candidate_address, candidate_value));
                            } else {
                                // Keep the Deck 1 prefix/suffix and vary one
                                // aligned intermediate field locally. This
                                // discovers, rather than assumes, per-deck
                                // differences such as 90/78/50.
                                for position in 0..inner.len().saturating_sub(1) {
                                    for replacement in (0..=4095usize).step_by(8) {
                                        if replacement == inner[position] { continue; }
                                        let mut candidate_inner = inner.to_vec(); candidate_inner[position] = replacement;
                                        if let Some((candidate_address, candidate_value)) = resolve(deck_objects[deck], &candidate_inner) {
                                            let mut path = vec![selectors[deck]]; path.extend(candidate_inner);
                                            matches.push((path, candidate_address, candidate_value));
                                        }
                                    }
                                }
                            }
                            matches.sort_by_key(|(path, _, _)| (path.len(), path.iter().sum::<usize>()));
                            matches.dedup_by(|left, right| left.0 == right.0);
                            for (path, candidate_address, candidate_value) in matches {
                                if candidate_address != address && candidate_value != value {
                                    all_paths.push((deck + 1, path, candidate_address, candidate_value));
                                }
                            }
                        }
                    }
                    all_paths.sort_by_key(|(deck, path, _, _)| (*deck, path.len(), path.iter().sum::<usize>()));
                    all_paths.dedup_by(|left, right| left.0 == right.0 && left.1 == right.1);
                    let decks = all_paths.iter().map(|item| item.0).collect::<HashSet<_>>().len();
                    let mut output = BufWriter::new(std::fs::File::create(output_path).unwrap_or_else(|error| { eprintln!("{error}"); std::process::exit(1) }));
                    writeln!(output, "RKBX_POINTER_LIST\t2").unwrap();
                    writeln!(output, "METHOD\ttrackinfo-forward-deck1-derived").unwrap();
                    writeln!(output, "SETTINGS\tdeck1_pointer_depth={POINTER_DEPTH}\tlocal_deck_derivation=one_intermediate_offset").unwrap();
                    for (deck, path, address, value) in &all_paths {
                        let chain = path.iter().map(|offset| format!("{offset:X}")).collect::<Vec<_>>().join(" ");
                        let safe = value.replace('\t', "\\t").replace('\r', "\\r").replace('\n', "\\n");
                        writeln!(output, "PATH\troot+0x{root:X}\t{chain}").unwrap();
                        writeln!(output, "TRACK_PATH\tdeck={deck}\troot+0x{root:X}\t{chain}").unwrap();
                        writeln!(output, "TRACK_VALUE\tdeck={deck}\taddress=0x{address:X}\tvalue={safe}").unwrap();
                    }
                    writeln!(output, "COMPLETE\tpaths={}", all_paths.len()).unwrap(); output.flush().unwrap();
                    println!("RKBX_TRACKINFO_FORWARD_COMPLETE\tpaths={}\tdecks={decks}\tfile={output_path}", all_paths.len());
                    if decks != 4 { eprintln!("Deck 1 discovery could not be derived and validated on all four decks"); std::process::exit(1); }
                }
                Err(error) => { eprintln!("Deck-object TrackInfo discovery failed: {}", error.detail.unwrap_or_default()); std::process::exit(1); }
            }
            true
        }
        Some("--discover-trackinfo-local-spider") => {
            use std::collections::HashSet;
            use std::io::{BufWriter, Write};
            let Some(root) = args.get(2).and_then(|value| usize::from_str_radix(value.trim_start_matches("root+0x").trim_start_matches("0x"), 16).ok()) else {
                eprintln!("Usage: rkbx_link --discover-trackinfo-local-spider <root-offset> <offsets-file> <reference-version> <output-file>"); std::process::exit(2)
            };
            let (Some(offsets_path), Some(reference_version), Some(output_path)) = (args.get(3), args.get(4), args.get(5)) else {
                eprintln!("Usage: rkbx_link --discover-trackinfo-local-spider <root-offset> <offsets-file> <reference-version> <output-file>"); std::process::exit(2)
            };
            let utility_logger = Rc::new(Logger::new(false));
            let map = RekordboxOffsets::from_file(offsets_path, ScopedLogger::new(&utility_logger, "TrackInfo local spider")).unwrap_or_else(|error| { eprintln!("{error}"); std::process::exit(1) });
            let Some(reference) = map.get(reference_version).filter(|entry| entry.track_info.len() >= 4) else { eprintln!("Reference version {reference_version} has no four-deck TrackInfo layout"); std::process::exit(1) };
            match MacMemory::new() {
                Ok(memory) => {
                    let read_pointer = |address: usize| memory.read_bytes(address, 8).ok().and_then(|bytes| <[u8; 8]>::try_from(bytes).ok()).map(usize::from_ne_bytes);
                    let Some(deck_table) = read_pointer(memory.base_address.saturating_add(root)) else { eprintln!("The confirmed deck root is unreadable"); std::process::exit(1) };
                    let selectors = [0usize, 8, 0x10, 0x18];
                    let deck_objects: Vec<usize> = selectors.iter().filter_map(|selector| read_pointer(deck_table.saturating_add(*selector))).collect();
                    if deck_objects.len() != 4 { eprintln!("The confirmed root did not resolve four deck objects"); std::process::exit(1) }
                    let reference_fields: Vec<Vec<usize>> = reference.track_info.iter().take(4).map(|pointer| pointer.offsets.iter().skip(2).copied().collect()).collect();
                    if reference_fields.iter().any(|fields| fields.len() != reference_fields[0].len()) { eprintln!("The reference TrackInfo paths do not share one depth"); std::process::exit(1) }
                    let deltas: Vec<isize> = std::iter::once(0).chain((1..=8).flat_map(|step| [step * 8, -(step * 8)])).collect();
                    let shifted = |base: usize, delta: isize| -> Option<usize> { if delta >= 0 { base.checked_add(delta as usize) } else { base.checked_sub((-delta) as usize) } };
                    let valid_trackinfo = |address: usize| -> Option<String> { let value=memory.read_c_string(address,240)?;let lines:Vec<&str>=value.lines().take(3).collect();(lines.len()>=2&&lines[0].starts_with("Title: ")&&lines.iter().all(|line|line.contains(": "))).then_some(value) };
                    fn search(
                        depth: usize, addresses: [usize;4], chosen: &mut Vec<isize>, deltas: &[isize],
                        reference_fields: &[Vec<usize>], read_pointer: &dyn Fn(usize)->Option<usize>,
                        shifted: &dyn Fn(usize,isize)->Option<usize>, valid_trackinfo: &dyn Fn(usize)->Option<String>,
                        final_offsets: [usize;4]
                    ) -> Option<(Vec<isize>,[usize;4],[String;4])> {
                        if depth == reference_fields[0].len() {
                            for delta in -16isize..=16 {
                                let mut finals=[0usize;4];let mut values=Vec::new();let mut valid=true;
                                for deck in 0..4 {let Some(offset)=shifted(final_offsets[deck],delta)else{valid=false;break};finals[deck]=addresses[deck].saturating_add(offset);let Some(value)=valid_trackinfo(finals[deck])else{valid=false;break};values.push(value)}
                                if valid&&finals.into_iter().collect::<HashSet<_>>().len()==4&&values.iter().collect::<HashSet<_>>().len()==4 {
                                    let values:[String;4]=values.try_into().ok()?;let mut result=chosen.clone();result.push(delta);return Some((result,finals,values))
                                }
                            }
                            return None
                        }
                        for delta in deltas {
                            let mut next=[0usize;4];let mut valid=true;
                            for deck in 0..4 {let Some(offset)=shifted(reference_fields[deck][depth],*delta)else{valid=false;break};let Some(pointer)=read_pointer(addresses[deck].saturating_add(offset))else{valid=false;break};next[deck]=pointer}
                            if !valid {continue}chosen.push(*delta);if let Some(result)=search(depth+1,next,chosen,deltas,reference_fields,read_pointer,shifted,valid_trackinfo,final_offsets){return Some(result)}chosen.pop();
                        }
                        None
                    }
                    let final_offsets=[reference.track_info[0].final_offset,reference.track_info[1].final_offset,reference.track_info[2].final_offset,reference.track_info[3].final_offset];
                    let Some((chosen,addresses,values))=search(0,deck_objects.clone().try_into().unwrap(),&mut Vec::new(),&deltas,&reference_fields,&read_pointer,&shifted,&valid_trackinfo,final_offsets) else {eprintln!("The local TrackInfo spider found no coherent four-deck structure within ±0x40 of the {reference_version} internal offsets");std::process::exit(1)};
                    let mut output=BufWriter::new(std::fs::File::create(output_path).unwrap_or_else(|error|{eprintln!("{error}");std::process::exit(1)}));
                    writeln!(output,"RKBX_POINTER_LIST\t2").unwrap();writeln!(output,"METHOD\ttrackinfo-local-structure-spider").unwrap();writeln!(output,"REFERENCE\tversion={reference_version}\trole=hypothesis-only").unwrap();
                    for deck in 0..4 {let mut path=vec![selectors[deck]];for (index,delta) in chosen[..chosen.len()-1].iter().enumerate(){path.push(shifted(reference_fields[deck][index],*delta).unwrap())}path.push(shifted(final_offsets[deck],*chosen.last().unwrap()).unwrap());let chain=path.iter().map(|offset|format!("{offset:X}")).collect::<Vec<_>>().join(" ");let safe=values[deck].replace('\t',"\\t").replace('\r',"\\r").replace('\n',"\\n");writeln!(output,"PATH\troot+0x{root:X}\t{chain}").unwrap();writeln!(output,"TRACK_PATH\tdeck={}\troot+0x{root:X}\t{chain}",deck+1).unwrap();writeln!(output,"TRACK_VALUE\tdeck={}\taddress=0x{:X}\tvalue={safe}",deck+1,addresses[deck]).unwrap()}
                    writeln!(output,"COMPLETE\tpaths=4").unwrap();output.flush().unwrap();
                    println!("RKBX_TRACKINFO_LOCAL_SPIDER_COMPLETE\tpaths=4\tdecks=4\treference={reference_version}\tdeltas={}\tfile={output_path}",chosen.iter().map(|delta|format!("{delta:+X}")).collect::<Vec<_>>().join(","));
                }
                Err(error)=>{eprintln!("TrackInfo local spider failed: {}",error.detail.unwrap_or_default());std::process::exit(1)}
            }
            true
        }
        Some("--scan-trackinfo-from-deck-root") => {
            use std::collections::{HashMap, HashSet};
            use std::io::{BufRead, BufReader, BufWriter, Write};
            let Some(root) = args.get(2).and_then(|value| usize::from_str_radix(
                value.trim_start_matches("root+0x").trim_start_matches("0x"), 16
            ).ok()) else {
                eprintln!("Usage: rkbx_link --scan-trackinfo-from-deck-root <root-offset> <trackinfo-address-file> <output-file>");
                std::process::exit(2);
            };
            let (Some(address_path), Some(output_path)) = (args.get(3), args.get(4)) else {
                eprintln!("Usage: rkbx_link --scan-trackinfo-from-deck-root <root-offset> <trackinfo-address-file> <output-file>");
                std::process::exit(2);
            };
            match MacMemory::new() {
                Ok(memory) => {
                    let read_pointer = |address: usize| memory.read_bytes(address, 8).ok()
                        .and_then(|bytes| <[u8; 8]>::try_from(bytes).ok())
                        .map(usize::from_ne_bytes);
                    let Some(deck_table) = read_pointer(memory.base_address.saturating_add(root)) else {
                        eprintln!("The Step 2 deck root is not readable in the current Rekordbox process");
                        std::process::exit(1);
                    };
                    let selectors = [0usize, 8, 0x10, 0x18];
                    let deck_objects: Vec<(usize, usize)> = selectors.iter().enumerate().filter_map(|(deck, selector)| {
                        read_pointer(deck_table.saturating_add(*selector)).map(|object| (deck, object))
                    }).collect();
                    if deck_objects.len() != 4 {
                        eprintln!("The Step 2 root did not resolve all four live deck objects");
                        std::process::exit(1);
                    }
                    let input = BufReader::new(std::fs::File::open(address_path).unwrap_or_else(|error| {
                        eprintln!("Unable to open {address_path}: {error}"); std::process::exit(1);
                    }));
                    let targets: Vec<usize> = input.lines().map_while(Result::ok).filter_map(|line| {
                        line.split('\t').next()?.strip_prefix("0x").and_then(|value| usize::from_str_radix(value, 16).ok())
                    }).collect();
                    if targets.is_empty() {
                        eprintln!("The independent TrackInfo inventory contains no destination address");
                        std::process::exit(1);
                    }
                    let partial = std::path::PathBuf::from(output_path).with_extension("partial");
                    let mut output = BufWriter::new(std::fs::File::create(&partial).unwrap_or_else(|error| {
                        eprintln!("Unable to create {}: {error}", partial.display()); std::process::exit(1);
                    }));
                    writeln!(output, "RKBX_POINTER_LIST\t2").unwrap();
                    writeln!(output, "METHOD\ttrackinfo-reverse-search-anchored-to-step2-deck-objects").unwrap();
                    writeln!(output, "SETTINGS\tmax_offset=4095\tmax_offsets_per_node=all\tmax_depth=6").unwrap();

                    // A memory location can be reached through many equivalent
                    // reverse paths. Keep one shortest path per independent
                    // TrackInfo origin instead of multiplying every equivalent
                    // route. This preserves all endpoint/deck evidence while
                    // preventing combinatorial path duplication.
                    #[derive(Clone, Copy)]
                    struct SearchState { address: usize, origin: u32, path: u32 }
                    #[derive(Clone, Copy)]
                    struct PathNode { offset: u32, parent: u32 }
                    #[derive(Clone, Copy)]
                    struct OriginPath { origin: u32, path: u32 }
                    const NO_PATH: u32 = u32::MAX;
                    let materialize_path = |nodes: &[PathNode], first_offset: usize, mut path: u32| {
                        let mut offsets = vec![first_offset];
                        while path != NO_PATH {
                            let node = nodes[path as usize];
                            offsets.push(node.offset as usize);
                            path = node.parent;
                        }
                        offsets
                    };
                    let mut frontier: Vec<SearchState> = targets.into_iter().enumerate()
                        .map(|(origin, target)| SearchState { address: target, origin: origin as u32, path: NO_PATH }).collect();
                    let mut seen: HashSet<(usize, u32)> = frontier.iter()
                        .map(|state| (state.address, state.origin)).collect();
                    let mut path_nodes: Vec<PathNode> = Vec::new();
                    let mut found: Vec<(usize, Vec<usize>, usize)> = Vec::new();
                    let mut depth = 0usize;
                    const MAX_DEPTH: usize = 6;
                    const MAX_REPRESENTABLE_STATES: usize = 60_000_000;
                    while !frontier.is_empty() && depth < MAX_DEPTH {
                        depth += 1;
                        let layer_targets: Vec<usize> = frontier.iter().map(|state| state.address).collect();
                        let mut references = memory.scan_pointer_ranges(&layer_targets, 4095, usize::MAX).unwrap_or_default();
                        references.sort_unstable_by_key(|item| (item.target, item.offset, item.location));
                        let paths_by_target: HashMap<usize, Vec<OriginPath>> = frontier.iter().fold(HashMap::new(), |mut map, state| {
                            map.entry(state.address).or_insert_with(Vec::new).push(OriginPath { origin: state.origin, path: state.path }); map
                        });
                        let mut next = Vec::new();
                        for reference in references {
                            let Some(paths) = paths_by_target.get(&reference.target) else { continue };
                            for origin_path in paths {
                                let mut anchored = false;
                                for (deck, object) in &deck_objects {
                                    if reference.location >= *object && reference.location.saturating_sub(*object) <= 4095 {
                                        let mut offsets = vec![selectors[*deck], reference.location - *object];
                                        offsets.extend(materialize_path(&path_nodes, reference.offset, origin_path.path));
                                        found.push((*deck, offsets, reference.target));
                                        anchored = true;
                                    }
                                }
                                // TrackInfo is independent from the four-level
                                // Master-BPM scan. Retain anchors found at any
                                // level and stop expanding only at its own
                                // six-level terminal depth.
                                if depth < MAX_DEPTH && !anchored && seen.insert((reference.location, origin_path.origin)) {
                                    if path_nodes.len() >= u32::MAX as usize {
                                        eprintln!("The TrackInfo path-node table exceeded its representable size. No partial pointer list was written.");
                                        std::process::exit(1);
                                    }
                                    let path = path_nodes.len() as u32;
                                    path_nodes.push(PathNode { offset: reference.offset as u32, parent: origin_path.path });
                                    next.push(SearchState { address: reference.location, origin: origin_path.origin, path });
                                }
                            }
                        }
                        println!("RKBX_ANCHORED_STAGE\tdepth={depth}\ttargets={}\tstates={}\tanchored={}", layer_targets.len(), next.len(), found.len());
                        if seen.len() > MAX_REPRESENTABLE_STATES {
                            drop(output);
                            let _ = std::fs::remove_file(&partial);
                            eprintln!("RKBX_ANCHORED_RESOURCE_MISMATCH\tstates={}\tmaximum_representable_states={MAX_REPRESENTABLE_STATES}\tdepth={depth}", seen.len());
                            eprintln!("The complete TrackInfo reverse search cannot be represented safely. No partial pointer list was written.");
                            std::process::exit(1);
                        }
                        frontier = next;
                    }
                    found.sort_by_key(|(deck, offsets, target)| (*deck, offsets.len(), offsets.iter().sum::<usize>(), *target));
                    found.dedup_by(|left, right| left.0 == right.0 && left.1 == right.1);
                    for (deck, offsets, _) in &found {
                        let chain = offsets.iter().map(|offset| format!("{offset:X}")).collect::<Vec<_>>().join(" ");
                        writeln!(output, "PATH\troot+0x{root:X}\t{chain}").unwrap();
                        writeln!(output, "TRACK_PATH\tdeck={}\troot+0x{root:X}\t{chain}", deck + 1).unwrap();
                    }
                    writeln!(output, "COMPLETE\tpaths={}", found.len()).unwrap();
                    writeln!(output, "ANCHORED_COMPLETE\tpaths={}\tdecks={}\tdepth={depth}", found.len(), found.iter().map(|item| item.0).collect::<HashSet<_>>().len()).unwrap();
                    output.flush().unwrap();
                    drop(output);
                    std::fs::rename(&partial, output_path).unwrap();
                    println!("RKBX_TRACKINFO_ANCHORED_COMPLETE\tpaths={}\tdecks={}\tdepth={depth}\tfile={output_path}", found.len(), found.iter().map(|item| item.0).collect::<HashSet<_>>().len());
                    if found.iter().map(|item| item.0).collect::<HashSet<_>>().len() != 4 { std::process::exit(1); }
                }
                Err(error) => { eprintln!("Anchored TrackInfo search failed: {}", error.detail.unwrap_or_default()); std::process::exit(1); }
            }
            true
        }
        Some("--find-common-trackinfo-path") => {
            use std::io::{BufRead,BufReader};
            let Some(input_path)=args.get(2) else{eprintln!("Usage: rkbx_link --find-common-trackinfo-path <pointer-file>");std::process::exit(2)};
            match MacMemory::new(){Ok(memory)=>{
                let input=BufReader::new(std::fs::File::open(input_path).unwrap_or_else(|e|{eprintln!("{e}");std::process::exit(1)}));
                let read_ptr=|address:usize|memory.read_bytes(address,8).ok().and_then(|b|<[u8;8]>::try_from(b).ok()).map(usize::from_ne_bytes);
                let mut matches:Vec<(usize,usize,String,String,usize,Vec<usize>,Vec<String>)>=Vec::new();
                for line in input.lines().map_while(Result::ok){let fields:Vec<&str>=line.split('\t').collect();if fields.len()!=3||fields[0]!="PATH"{continue}
                    let Some(root)=fields[1].strip_prefix("root+0x").and_then(|v|usize::from_str_radix(v,16).ok())else{continue};let offsets:Vec<usize>=fields[2].split_whitespace().filter_map(|v|usize::from_str_radix(v,16).ok()).collect();if offsets.len()<2{continue}
                    for selector_index in 0..offsets.len()-1{let mut addresses=Vec::new();let mut values=Vec::new();let mut valid=true;
                        for selector in [0usize,8,0x10,0x18]{let mut path=offsets.clone();path[selector_index]=selector;let Some(mut address)=read_ptr(memory.base_address.saturating_add(root))else{valid=false;break};
                            for offset in &path[..path.len()-1]{let Some(next)=read_ptr(address.saturating_add(*offset))else{valid=false;break};address=next}if !valid{break}let final_address=address.saturating_add(path[path.len()-1]);let Some(value)=memory.read_c_string(final_address,240)else{valid=false;break};let lines:Vec<&str>=value.lines().take(3).collect();
                            if lines.len()<2||!lines[0].starts_with("Title: ")||!lines.iter().all(|line|line.contains(": ")){valid=false;break}addresses.push(final_address);values.push(value);
                        }if valid&&addresses.iter().collect::<std::collections::HashSet<_>>().len()==4{matches.push((offsets.len(),offsets.iter().sum(),fields[1].into(),fields[2].into(),selector_index,addresses,values))}
                    }
                }matches.sort_by_key(|v|(v.0,v.1));if let Some((_,_,root,offsets,index,addresses,values))=matches.first(){print!("RKBX_TRACKINFO_COMMON\troot={root}\toffsets={offsets}\tselector_index={index}\taddresses={}",addresses.iter().map(|a|format!("0x{a:X}")).collect::<Vec<_>>().join(","));for(deck,value)in values.iter().enumerate(){print!("\tvalue{}={}",deck+1,value.replace('\t',"\\t").replace('\r',"\\r").replace('\n',"\\n"))}println!();}println!("RKBX_TRACKINFO_COMMON_COMPLETE\tmatches={}",matches.len());if matches.is_empty(){std::process::exit(1)}
            }Err(error)=>{eprintln!("Common TrackInfo analysis failed: {}",error.detail.unwrap_or_default());std::process::exit(1)}}true
        }
        Some("--validate-anchored-trackinfo") => {
            use std::io::{BufRead, BufReader};
            let Some(input_path)=args.get(2) else{eprintln!("Usage: rkbx_link --validate-anchored-trackinfo <pointer-file>");std::process::exit(2)};
            match MacMemory::new(){Ok(memory)=>{
                let read_ptr=|address:usize|memory.read_bytes(address,8).ok().and_then(|b|<[u8;8]>::try_from(b).ok()).map(usize::from_ne_bytes);
                let input=BufReader::new(std::fs::File::open(input_path).unwrap_or_else(|e|{eprintln!("{e}");std::process::exit(1)}));
                let mut candidates:Vec<Vec<(Vec<usize>,usize,String)>>=vec![Vec::new(),Vec::new(),Vec::new(),Vec::new()];
                for line in input.lines().map_while(Result::ok){let fields:Vec<&str>=line.split('\t').collect();if fields.len()!=4||fields[0]!="TRACK_PATH"{continue}
                    let Some(deck)=fields[1].strip_prefix("deck=").and_then(|v|v.parse::<usize>().ok()).filter(|v|(1..=4).contains(v))else{continue};
                    let Some(root)=fields[2].strip_prefix("root+0x").and_then(|v|usize::from_str_radix(v,16).ok())else{continue};
                    let offsets:Vec<usize>=fields[3].split_whitespace().filter_map(|v|usize::from_str_radix(v,16).ok()).collect();if offsets.is_empty(){continue}
                    let Some(mut address)=read_ptr(memory.base_address.saturating_add(root))else{continue};let mut valid=true;
                    for offset in &offsets[..offsets.len()-1]{let Some(next)=read_ptr(address.saturating_add(*offset))else{valid=false;break};address=next}if !valid{continue}
                    let final_address=address.saturating_add(offsets[offsets.len()-1]);let Some(value)=memory.read_c_string(final_address,240)else{continue};
                    let lines:Vec<&str>=value.lines().take(3).collect();if lines.len()<2||!lines[0].starts_with("Title: ")||!lines.iter().all(|item|item.contains(": ")){continue}
                    candidates[deck-1].push((offsets,final_address,value));
                }
                for deck_candidates in &mut candidates {deck_candidates.sort_by_key(|candidate|(candidate.0.len(),candidate.0.iter().sum::<usize>()));}
                let mut used_addresses=std::collections::HashSet::new();let mut used_values=std::collections::HashSet::new();
                let mut best:Vec<Option<(Vec<usize>,usize,String)>>=vec![None,None,None,None];
                for (deck,deck_candidates) in candidates.into_iter().enumerate(){for candidate in deck_candidates{if used_addresses.contains(&candidate.1)||used_values.contains(&candidate.2){continue}used_addresses.insert(candidate.1);used_values.insert(candidate.2.clone());best[deck]=Some(candidate);break}}
                if best.iter().all(Option::is_some){print!("RKBX_TRACKINFO_ANCHORED_VALID");for(deck,item)in best.into_iter().enumerate(){let(offsets,address,value)=item.unwrap();print!("\tpath{}={}",deck+1,offsets.iter().map(|v|format!("{v:X}")).collect::<Vec<_>>().join(" "));print!("\taddress{}=0x{address:X}\tvalue{}={}",deck+1,deck+1,value.replace('\t',"\\t").replace('\r',"\\r").replace('\n',"\\n"))}println!()}
                else{eprintln!("The anchored list did not resolve one live TrackInfo structure for every deck");std::process::exit(1)}
            }Err(error)=>{eprintln!("Anchored TrackInfo validation failed: {}",error.detail.unwrap_or_default());std::process::exit(1)}}true
        }
        Some("--intersect-anchored-trackinfo") => {
            use std::collections::HashSet;
            use std::io::{BufRead, BufReader, BufWriter, Write};
            let (Some(before_path), Some(after_path), Some(output_path)) = (args.get(2), args.get(3), args.get(4)) else {
                eprintln!("Usage: rkbx_link --intersect-anchored-trackinfo <before> <after> <output>");
                std::process::exit(2);
            };
            let read_paths = |path: &str| -> HashSet<(usize, String, String)> {
                BufReader::new(std::fs::File::open(path).unwrap_or_else(|error| { eprintln!("Unable to open {path}: {error}"); std::process::exit(1) }))
                    .lines().map_while(Result::ok).filter_map(|line| {
                        let fields: Vec<&str> = line.split('\t').collect();
                        if fields.len() != 4 || fields[0] != "TRACK_PATH" { return None; }
                        let deck = fields[1].strip_prefix("deck=")?.parse::<usize>().ok()?;
                        Some((deck, fields[2].to_string(), fields[3].to_string()))
                    }).collect()
            };
            let before = read_paths(before_path);
            let after = read_paths(after_path);
            let mut retained: Vec<_> = before.intersection(&after).cloned().collect();
            retained.sort_by_key(|(deck, _, offsets)| (*deck, offsets.split_whitespace().count(), offsets.to_string()));
            let file = std::fs::File::create(output_path).unwrap_or_else(|error| { eprintln!("Unable to create {output_path}: {error}"); std::process::exit(1) });
            let mut output = BufWriter::new(file);
            writeln!(output, "RKBX_POINTER_LIST\t2").unwrap();
            writeln!(output, "METHOD\ttrackinfo-structural-intersection").unwrap();
            for (deck, root, offsets) in &retained {
                writeln!(output, "PATH\t{root}\t{offsets}").unwrap();
                writeln!(output, "TRACK_PATH\tdeck={deck}\t{root}\t{offsets}").unwrap();
            }
            writeln!(output, "COMPLETE\tpaths={}", retained.len()).unwrap();
            output.flush().unwrap();
            let decks = retained.iter().map(|item| item.0).collect::<HashSet<_>>().len();
            println!("RKBX_TRACKINFO_INTERSECTION\tpaths={}\tdecks={decks}\tfile={output_path}", retained.len());
            if decks != 4 {
                eprintln!("No complete TrackInfo pointer path was identical before and after the track change. The saved first inventory remains available; the wizard will not reset it or accept a speculative partial path.");
                std::process::exit(1);
            }
            true
        }
        Some("--search-trackinfo-nearby") => {
            use std::io::{BufWriter, Write};
            let Some(root) = args.get(2).and_then(|value| usize::from_str_radix(value.trim_start_matches("root+0x").trim_start_matches("0x"), 16).ok()) else {
                eprintln!("Usage: rkbx_link --search-trackinfo-nearby <root-offset> (--auto <output-file> [radius] | <four titles> <output-file> [radius])");
                std::process::exit(2);
            };
            let automatic = args.get(3).is_some_and(|value| value == "--auto");
            let (titles, output_path, radius_arg) = if automatic {
                (Vec::new(), args.get(4), args.get(5))
            } else {
                (args.iter().skip(3).take(4).map(|title| format!("Title: {title}").into_bytes()).collect::<Vec<_>>(), args.get(7), args.get(8))
            };
            let Some(output_path) = output_path else { eprintln!("An output file is required"); std::process::exit(2) };
            if !automatic && titles.len() != 4 { eprintln!("Four exact live deck titles are required"); std::process::exit(2); }
            let radius = radius_arg.and_then(|value| usize::from_str_radix(value.trim_start_matches("0x"), 16).ok()).unwrap_or(0x10).min(0x80);
            let aligned_window = |center: usize| -> Vec<usize> {
                let start = center.saturating_sub(radius) & !7usize;
                let end = center.saturating_add(radius);
                (start..=end).step_by(8).collect()
            };
            let byte_window = |center: usize| -> Vec<usize> {
                (center.saturating_sub(radius)..=center.saturating_add(radius)).collect()
            };
            match MacMemory::new() {
                Ok(memory) => {
                    let read_ptr = |address: usize| memory.read_bytes(address, 8).ok()
                        .and_then(|bytes| <[u8; 8]>::try_from(bytes).ok()).map(usize::from_ne_bytes);
                    let Some(deck_table) = read_ptr(memory.base_address + root) else { eprintln!("The confirmed deck root is unreadable"); std::process::exit(1) };
                    let file = std::fs::File::create(output_path).unwrap_or_else(|error| { eprintln!("Unable to create {output_path}: {error}"); std::process::exit(1) });
                    let mut output = BufWriter::new(file);
                    writeln!(output, "RKBX_TRACKINFO_NEARBY\t1\troot=0x{root:X}\tradius=0x{radius:X}").unwrap();
                    let selectors = [0usize, 8, 0x10, 0x18];
                    let deck_slots = [0x88usize, 0x70, 0x48, 0x48];
                    let mut total = 0usize;
                    for deck in 0..4 {
                        let Some(deck_object) = read_ptr(deck_table.saturating_add(selectors[deck])) else { continue };
                        let mut deck_matches = 0usize;
                        for branch in aligned_window(0x280) {
                            let Some(level2) = read_ptr(deck_object.saturating_add(branch)) else { continue };
                            for second in aligned_window(0x38) {
                                let Some(level3) = read_ptr(level2.saturating_add(second)) else { continue };
                                for slot in aligned_window(deck_slots[deck]) {
                                    let Some(level4) = read_ptr(level3.saturating_add(slot)) else { continue };
                                    for fourth in aligned_window(0x28) {
                                        let Some(level5) = read_ptr(level4.saturating_add(fourth)) else { continue };
                                        for fifth in aligned_window(0xF0) {
                                            let Some(text_object) = read_ptr(level5.saturating_add(fifth)) else { continue };
                                            for final_offset in byte_window(0x6) {
                                                let final_address = text_object.saturating_add(final_offset);
                                                let preview = memory.read_c_string(final_address, 240).unwrap_or_default();
                                                let exact_match = !automatic && preview.as_bytes().starts_with(&titles[deck]);
                                                let structural_match = automatic && preview.starts_with("Title: ")
                                                    && preview.lines().take(3).filter(|line| line.contains(": ")).count() >= 2;
                                                if exact_match || structural_match {
                                                    let safe_preview = preview.replace('\t', "\\t").replace('\r', "\\r").replace('\n', "\\n");
                                                    writeln!(output, "TRACK_PATH\tdeck={}\troot+0x{root:X}\t{:X} {:X} {:X} {:X} {:X} {:X} {:X}\taddress=0x{final_address:X}\tvalue={safe_preview}", deck + 1, selectors[deck], branch, second, slot, fourth, fifth, final_offset).unwrap();
                                                    deck_matches += 1; total += 1;
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        println!("RKBX_TRACKINFO_DECK\tdeck={}\tmatches={deck_matches}", deck + 1);
                    }
                    writeln!(output, "COMPLETE\tpaths={total}").unwrap(); output.flush().unwrap();
                    println!("RKBX_TRACKINFO_NEARBY_COMPLETE\tpaths={total}\tfile={output_path}");
                    if total == 0 { std::process::exit(1); }
                }
                Err(error) => { eprintln!("Nearby TrackInfo search failed: {}", error.detail.unwrap_or_default()); std::process::exit(1); }
            }
            true
        }
        Some("--validate-trackinfo-nearby") => {
            use std::io::{BufRead, BufReader, BufWriter, Write};
            let Some(input_path) = args.get(2) else { eprintln!("An input candidate file is required"); std::process::exit(2) };
            let automatic = args.get(3).is_some_and(|value| value == "--auto");
            let (titles, output_path) = if automatic {
                (Vec::new(), args.get(4))
            } else {
                (args.iter().skip(3).take(4).map(|title| format!("Title: {title}").into_bytes()).collect::<Vec<_>>(), args.get(7))
            };
            let Some(output_path) = output_path else {
                eprintln!("Usage: rkbx_link --validate-trackinfo-nearby <input-file> (--auto <output-file> | <four titles> <output-file>)"); std::process::exit(2)
            };
            match MacMemory::new() {
                Ok(memory) => {
                    let input=BufReader::new(std::fs::File::open(input_path).unwrap_or_else(|error|{eprintln!("{error}");std::process::exit(1)}));
                    let mut output=BufWriter::new(std::fs::File::create(output_path).unwrap_or_else(|error|{eprintln!("{error}");std::process::exit(1)}));
                    writeln!(output,"RKBX_TRACKINFO_NEARBY\t1\trescan=true").unwrap();
                    let read_ptr=|address:usize|memory.read_bytes(address,8).ok().and_then(|bytes|<[u8;8]>::try_from(bytes).ok()).map(usize::from_ne_bytes);
                    let mut tested=0usize;let mut valid=0usize;let mut decks=std::collections::HashSet::new();
                    for line in input.lines().map_while(Result::ok){let fields:Vec<&str>=line.split('\t').collect();if fields.len()<5||fields[0]!="TRACK_PATH"{continue}tested+=1;
                        let Some(deck)=fields[1].strip_prefix("deck=").and_then(|v|v.parse::<usize>().ok()).filter(|v|(1..=4).contains(v))else{continue};
                        let Some(root)=fields[2].strip_prefix("root+0x").and_then(|v|usize::from_str_radix(v,16).ok())else{continue};
                        let offsets:Vec<usize>=fields[3].split_whitespace().filter_map(|v|usize::from_str_radix(v,16).ok()).collect();if offsets.is_empty(){continue}
                        let Some(mut address)=read_ptr(memory.base_address.saturating_add(root))else{continue};let mut failed=false;for offset in &offsets[..offsets.len()-1]{let Some(next)=read_ptr(address.saturating_add(*offset))else{failed=true;break};address=next}if failed{continue}let final_address=address.saturating_add(offsets[offsets.len()-1]);
                        let preview=memory.read_c_string(final_address,240).unwrap_or_default();
                        let exact_match=!automatic&&preview.as_bytes().starts_with(&titles[deck-1]);
                        let structural_match=automatic&&preview.starts_with("Title: ")&&preview.lines().take(3).filter(|line|line.contains(": ")).count()>=2;
                        if exact_match||structural_match{let safe=preview.replace('\t',"\\t").replace('\r',"\\r").replace('\n',"\\n");writeln!(output,"TRACK_PATH\tdeck={deck}\t{}\t{}\taddress=0x{final_address:X}\tvalue={safe}",fields[2],fields[3]).unwrap();valid+=1;decks.insert(deck);}
                    }
                    writeln!(output,"COMPLETE\tpaths={valid}").unwrap();output.flush().unwrap();println!("RKBX_TRACKINFO_NEARBY_RESCAN\tvalid={valid}\ttested={tested}\tdecks={}\tfile={output_path}",decks.len());if decks.len()!=4{std::process::exit(1)}
                }
                Err(error)=>{eprintln!("Nearby TrackInfo validation failed: {}",error.detail.unwrap_or_default());std::process::exit(1)}
            } true
        }
        Some("--validate-trackinfo-paths-exact") => {
            use std::io::{BufRead, BufReader};
            let Some(input_path) = args.get(2) else { eprintln!("Usage: ... <pointer-file> <title1> <title2> <title3> <title4>"); std::process::exit(2) };
            let titles: Vec<String> = args.iter().skip(3).take(4).map(|value| format!("Title: {value}")).collect();
            if titles.len() != 4 { eprintln!("Four exact titles are required"); std::process::exit(2); }
            match MacMemory::new() {
                Ok(memory) => {
                    let read_pointer = |address: usize| memory.read_bytes(address, 8).ok()
                        .and_then(|bytes| <[u8; 8]>::try_from(bytes).ok()).map(usize::from_ne_bytes);
                    let input = BufReader::new(std::fs::File::open(input_path).unwrap_or_else(|error| { eprintln!("{error}"); std::process::exit(1) }));
                    let mut matches: Vec<Vec<(String, String, usize, String)>> = vec![Vec::new(), Vec::new(), Vec::new(), Vec::new()];
                    for line in input.lines().map_while(Result::ok) {
                        let fields: Vec<&str> = line.split('\t').collect();
                        if fields.len() != 4 || fields[0] != "TRACK_PATH" { continue; }
                        let Some(deck) = fields[1].strip_prefix("deck=").and_then(|value| value.parse::<usize>().ok()).filter(|value| (1..=4).contains(value)) else { continue; };
                        let Some(root) = fields[2].strip_prefix("root+0x").and_then(|value| usize::from_str_radix(value, 16).ok()) else { continue; };
                        let offsets: Vec<usize> = fields[3].split_whitespace().filter_map(|value| usize::from_str_radix(value, 16).ok()).collect();
                        if offsets.is_empty() { continue; }
                        let Some(mut address) = read_pointer(memory.base_address.saturating_add(root)) else { continue; };
                        let mut readable = true;
                        for offset in &offsets[..offsets.len() - 1] {
                            let Some(next) = read_pointer(address.saturating_add(*offset)) else { readable = false; break; };
                            address = next;
                        }
                        if !readable { continue; }
                        let final_address = address.saturating_add(offsets[offsets.len() - 1]);
                        let Some(value) = memory.read_c_string(final_address, 240) else { continue; };
                        if value.lines().next() == Some(titles[deck - 1].as_str()) {
                            matches[deck - 1].push((fields[2].to_string(), fields[3].to_string(), final_address, value));
                        }
                    }
                    if matches.iter().any(Vec::is_empty) {
                        eprintln!("No saved structural path exactly matched the current title on every deck");
                        std::process::exit(1);
                    }
                    print!("RKBX_TRACK_EXACT");
                    for (deck, deck_matches) in matches.iter().enumerate() {
                        let (root, path, address, value) = &deck_matches[0];
                        let safe = value.replace('\t', "\\t").replace('\r', "\\r").replace('\n', "\\n");
                        print!("\troot{}={}\tpath{}={}\taddress{}=0x{:X}\tvalue{}={}", deck + 1, root, deck + 1, path, deck + 1, address, deck + 1, safe);
                    }
                    println!();
                    println!("RKBX_TRACK_EXACT_COMPLETE\tdecks=4");
                }
                Err(error) => { eprintln!("Exact TrackInfo validation failed: {}", error.detail.unwrap_or_default()); std::process::exit(1); }
            }
            true
        }
        Some("--validate-track-path-four-decks") => {
            use std::io::{BufRead, BufReader};
            let Some(input_path) = args.get(2) else { eprintln!("Usage: ... <pointer-file> <title1> <title2> <title3> <title4>"); std::process::exit(2) };
            let titles: Vec<String> = args.iter().skip(3).take(4).map(|v| format!("Title: {v}")).collect();
            if titles.len() != 4 { eprintln!("Four exact titles are required"); std::process::exit(2); }
            match MacMemory::new() {
                Ok(memory) => {
                    let input = BufReader::new(std::fs::File::open(input_path).unwrap_or_else(|e| { eprintln!("{e}"); std::process::exit(1) }));
                    let mut matches: Vec<(usize,usize,String,String,usize,Vec<usize>)> = Vec::new();
                    for line in input.lines().map_while(Result::ok) {
                        let fields:Vec<&str>=line.split('\t').collect(); if fields.len()!=3||fields[0]!="PATH"{continue}
                        let Some(root)=fields[1].strip_prefix("root+0x").and_then(|v|usize::from_str_radix(v,16).ok()) else{continue};
                        let offsets:Vec<usize>=fields[2].split_whitespace().filter_map(|v|usize::from_str_radix(v,16).ok()).collect(); if offsets.len()<2{continue}
                        for selector_index in 0..offsets.len()-1 {
                            let mut addresses=Vec::new(); let mut valid=true;
                            for (deck,selector) in [0usize,8,0x10,0x18].into_iter().enumerate() {
                                let mut path=offsets.clone(); path[selector_index]=selector;
                                let Some(mut address)=memory.read_bytes(memory.base_address+root,8).ok().and_then(|b|<[u8;8]>::try_from(b).ok()).map(usize::from_ne_bytes) else{valid=false;break};
                                for offset in &path[..path.len()-1] { let Some(next)=memory.read_bytes(address+*offset,8).ok().and_then(|b|<[u8;8]>::try_from(b).ok()).map(usize::from_ne_bytes) else{valid=false;break}; address=next; }
                                if !valid{break} let final_address=address+path[path.len()-1];
                                if !memory.read_bytes(final_address,titles[deck].len()).is_ok_and(|b|b==titles[deck].as_bytes()){valid=false;break} addresses.push(final_address);
                            }
                            if valid { matches.push((offsets.len(),offsets.iter().sum(),fields[1].to_string(),fields[2].to_string(),selector_index,addresses)); }
                        }
                    }
                    matches.sort_by_key(|v|(v.0,v.1));
                    if let Some((_,_,root,offsets,index,addresses))=matches.first(){ println!("RKBX_TRACK_COMMON\troot={root}\toffsets={offsets}\tselector_index={index}\taddresses={}",addresses.iter().map(|a|format!("0x{a:X}")).collect::<Vec<_>>().join(",")); }
                    println!("RKBX_TRACK_COMMON_COMPLETE\tmatches={}",matches.len());
                    if matches.is_empty(){std::process::exit(1)}
                }
                Err(error)=>{eprintln!("TrackInfo four-deck validation failed: {}",error.detail.unwrap_or_default());std::process::exit(1)}
            } true
        }
        Some("--capture-anlz-pointer-slots") => {
            use std::io::{BufRead, BufReader, BufWriter, Write};
            let (Some(address_path), Some(output_path)) = (args.get(2), args.get(3)) else {
                eprintln!("Usage: rkbx_link --capture-anlz-pointer-slots <anlz-addresses> <output-file>");
                std::process::exit(2);
            };
            let input = BufReader::new(std::fs::File::open(address_path).unwrap_or_else(|error| { eprintln!("{error}"); std::process::exit(1) }));
            let targets: Vec<usize> = input.lines().map_while(Result::ok).filter_map(|line| {
                line.split('\t').next().and_then(|raw| usize::from_str_radix(raw.trim_start_matches("0x"), 16).ok())
            }).collect();
            match MacMemory::new() {
                Ok(memory) => {
                    let references = memory.scan_pointer_ranges(&targets, 0, usize::MAX).unwrap_or_default();
                    let mut output = BufWriter::new(std::fs::File::create(output_path).unwrap_or_else(|error| { eprintln!("{error}"); std::process::exit(1) }));
                    writeln!(output, "RKBX_ANLZ_POINTER_SNAPSHOT\t1").unwrap();
                    for reference in &references { writeln!(output, "SLOT\t0x{:X}\t0x{:X}", reference.location, reference.target).unwrap(); }
                    writeln!(output, "COMPLETE\tslots={}", references.len()).unwrap();
                    output.flush().unwrap();
                    println!("RKBX_ANLZ_POINTER_SNAPSHOT_COMPLETE\tslots={}\tfile={output_path}", references.len());
                }
                Err(error) => { eprintln!("ANLZ pointer-slot capture failed: {}", error.detail.unwrap_or_default()); std::process::exit(1); }
            }
            true
        }
        Some("--discover-anlz-reference-layout") => {
            use std::collections::{HashMap, HashSet};
            use std::io::{BufRead, BufReader, BufWriter, Write};
            let (Some(address_path), Some(offsets_path), Some(reference_version), Some(output_path)) =
                (args.get(2), args.get(3), args.get(4), args.get(5)) else {
                    eprintln!("Usage: rkbx_link --discover-anlz-reference-layout <anlz-addresses> <offsets-file> <reference-version> <output-file>");
                    std::process::exit(2);
                };
            let utility_logger = Rc::new(Logger::new(false));
            let map = RekordboxOffsets::from_file(offsets_path, ScopedLogger::new(&utility_logger, "ANLZ reference-layout search"))
                .unwrap_or_else(|error| { eprintln!("{error}"); std::process::exit(1) });
            let Some(reference) = map.get(reference_version).filter(|entry| entry.anlz_path.len() >= 4) else {
                eprintln!("Reference version {reference_version} has no four-deck ANLZ layout"); std::process::exit(1)
            };
            let selectors: Vec<usize> = reference.anlz_path.iter().take(4).filter_map(|pointer| pointer.offsets.get(1).copied()).collect();
            let Some(reference_field) = reference.anlz_path[0].offsets.get(2).copied() else { eprintln!("The reference ANLZ path is too short"); std::process::exit(1) };
            if selectors.len() != 4 { eprintln!("The reference ANLZ selectors are incomplete"); std::process::exit(1) }
            let input = BufReader::new(std::fs::File::open(address_path).unwrap_or_else(|error| { eprintln!("{error}"); std::process::exit(1) }));
            let mut paths = HashMap::new();
            for line in input.lines().map_while(Result::ok) {
                let mut fields = line.splitn(2, '\t');
                let Some(address) = fields.next().and_then(|raw| usize::from_str_radix(raw.trim_start_matches("0x"), 16).ok()) else { continue };
                paths.insert(address, fields.next().unwrap_or_default().to_string());
            }
            match MacMemory::new() {
                Ok(memory) => {
                    let targets: Vec<usize> = paths.keys().copied().collect();
                    let string_references = memory.scan_pointer_ranges(&targets, 0, usize::MAX).unwrap_or_default();
                    let (module_start, module_end) = memory.main_module_range().unwrap_or((memory.base_address, memory.base_address));
                    let read_pointer = |address: usize| memory.read_bytes(address, 8).ok().and_then(|bytes| <[u8;8]>::try_from(bytes).ok()).map(usize::from_ne_bytes);
                    let deltas: Vec<isize> = std::iter::once(0).chain((1..=8).flat_map(|step| [step * 8, -(step * 8)])).collect();
                    let shifted = |base: usize, delta: isize| -> Option<usize> { if delta >= 0 { base.checked_add(delta as usize) } else { base.checked_sub((-delta) as usize) } };
                    // Build every ±0x40 field hypothesis first, then scan
                    // memory once for their containing deck objects. Scanning
                    // separately for each delta would traverse all Rekordbox
                    // memory seventeen times.
                    let mut object_variants: HashMap<usize,Vec<(usize,usize,String)>>=HashMap::new();
                    for delta in deltas {let Some(field)=shifted(reference_field,delta)else{continue};for reference in &string_references{if let Some(object)=reference.location.checked_sub(field){object_variants.entry(object).or_default().push((field,reference.target,paths.get(&reference.target).cloned().unwrap_or_default()));}}}
                    let objects:Vec<usize>=object_variants.keys().copied().collect();
                    let object_references=memory.scan_pointer_ranges(&objects,0,usize::MAX).unwrap_or_default();
                    let table_entries:HashMap<usize,usize>=object_references.iter().map(|reference|(reference.location,reference.target)).collect();
                    let mut tested=HashSet::new();let mut candidate_tables=Vec::new();
                    for reference in &object_references{let Some(base)=reference.location.checked_sub(selectors[0])else{continue};let Some(first_variants)=object_variants.get(&reference.target)else{continue};for(first_field,_,_)in first_variants{if !tested.insert((base,*first_field)){continue}let mut values=Vec::new();let mut addresses=Vec::new();let mut valid=true;for selector in &selectors{let Some(object)=table_entries.get(&base.saturating_add(*selector)).copied().or_else(||read_pointer(base.saturating_add(*selector)))else{valid=false;break};let Some((_,address,path))=object_variants.get(&object).and_then(|variants|variants.iter().find(|(field,_,_)|field==first_field))else{valid=false;break};addresses.push(*address);values.push(path.clone());}if valid&&addresses.iter().collect::<HashSet<_>>().len()==4&&values.iter().collect::<HashSet<_>>().len()==4{candidate_tables.push((base,*first_field,addresses,values));}}}
                    let bases:Vec<usize>=candidate_tables.iter().map(|item|item.0).collect();
                    let root_references=memory.scan_pointer_ranges(&bases,0,usize::MAX).unwrap_or_default();
                    let mut matches=Vec::new();for root in root_references.into_iter().filter(|root|root.location>=module_start&&root.location<module_end){for(_,field,addresses,values)in candidate_tables.iter().filter(|item|item.0==root.target){matches.push((root.location-memory.base_address,*field,addresses.clone(),values.clone()));}}
                    matches.sort_by_key(|item|(item.0,item.1));matches.dedup_by_key(|item|(item.0,item.1));
                    let Some((root,field,addresses,values))=matches.first() else {eprintln!("No module-relative four-deck ANLZ layout matched the {reference_version} internal shape within ±0x40");std::process::exit(1)};
                    let mut output=BufWriter::new(std::fs::File::create(output_path).unwrap_or_else(|error|{eprintln!("{error}");std::process::exit(1)}));
                    writeln!(output,"RKBX_POINTER_LIST\t2").unwrap();writeln!(output,"METHOD\tanlz-reference-shape-search").unwrap();writeln!(output,"REFERENCE\tversion={reference_version}\trole=hypothesis-only").unwrap();
                    for deck in 0..4 {let chain=format!("{:X} {:X} 0",selectors[deck],field);writeln!(output,"PATH\troot+0x{root:X}\t{chain}").unwrap();writeln!(output,"ANLZ_PATH\tdeck={}\troot+0x{root:X}\t{chain}\taddress=0x{:X}\tvalue={}",deck+1,addresses[deck],values[deck].replace('\t'," ")).unwrap();}
                    writeln!(output,"COMPLETE\tpaths=4").unwrap();output.flush().unwrap();
                    println!("RKBX_ANLZ_REFERENCE_LAYOUT_COMPLETE\tmatches={}\troot=root+0x{root:X}\tfield={field:X}\tpaths=4\tfile={output_path}",matches.len());
                }
                Err(error)=>{eprintln!("ANLZ reference-layout search failed: {}",error.detail.unwrap_or_default());std::process::exit(1)}
            }
            true
        }
        Some("--filter-changed-anlz-pointer-slots") => {
            use std::collections::{HashMap, HashSet};
            use std::io::{BufRead, BufReader, BufWriter, Write};
            let (Some(snapshot_path), Some(address_path), Some(output_path)) = (args.get(2), args.get(3), args.get(4)) else {
                eprintln!("Usage: rkbx_link --filter-changed-anlz-pointer-slots <snapshot> <current-addresses> <output-file>");
                std::process::exit(2);
            };
            let current = BufReader::new(std::fs::File::open(address_path).unwrap_or_else(|error| { eprintln!("{error}"); std::process::exit(1) }));
            let mut paths = HashMap::new();
            for line in current.lines().map_while(Result::ok) {
                let mut fields = line.splitn(2, '\t');
                let Some(address) = fields.next().and_then(|raw| usize::from_str_radix(raw.trim_start_matches("0x"), 16).ok()) else { continue };
                paths.insert(address, fields.next().unwrap_or_default().to_string());
            }
            match MacMemory::new() {
                Ok(memory) => {
                    let snapshot = BufReader::new(std::fs::File::open(snapshot_path).unwrap_or_else(|error| { eprintln!("{error}"); std::process::exit(1) }));
                    let mut changed_slots = 0usize;
                    let mut destinations = HashSet::new();
                    for line in snapshot.lines().map_while(Result::ok) {
                        let fields: Vec<&str> = line.split('\t').collect();
                        if fields.len() != 3 || fields[0] != "SLOT" { continue; }
                        let Some(slot) = usize::from_str_radix(fields[1].trim_start_matches("0x"), 16).ok() else { continue };
                        let Some(before) = usize::from_str_radix(fields[2].trim_start_matches("0x"), 16).ok() else { continue };
                        let Some(after) = memory.read_bytes(slot, 8).ok().and_then(|bytes| <[u8; 8]>::try_from(bytes).ok()).map(usize::from_ne_bytes) else { continue };
                        if after != before && paths.contains_key(&after) { changed_slots += 1; destinations.insert(after); }
                    }
                    let mut destinations: Vec<usize> = destinations.into_iter().collect();
                    destinations.sort_unstable();
                    let mut output = BufWriter::new(std::fs::File::create(output_path).unwrap_or_else(|error| { eprintln!("{error}"); std::process::exit(1) }));
                    for address in &destinations { writeln!(output, "0x{address:X}\t{}", paths.get(address).unwrap()).unwrap(); }
                    output.flush().unwrap();
                    println!("RKBX_ANLZ_CHANGED_COMPLETE\tslots={changed_slots}\tdestinations={}\tfile={output_path}", destinations.len());
                    if destinations.is_empty() { std::process::exit(1); }
                }
                Err(error) => { eprintln!("ANLZ behavioral filtering failed: {}", error.detail.unwrap_or_default()); std::process::exit(1); }
            }
            true
        }
        Some("--scan-anlz-dat") => {
            use std::io::{BufWriter, Cursor, Write};
            let Some(output_path) = args.get(2) else { eprintln!("Usage: rkbx_link --scan-anlz-dat <output-file>"); std::process::exit(2) };
            match MacMemory::new().and_then(|memory| memory.scan_anlz_dat_strings()) {
                Ok(matches) => {
                    let mut output = BufWriter::new(std::fs::File::create(output_path).unwrap_or_else(|e| { eprintln!("{e}"); std::process::exit(1) }));
                    // A suffix match alone also finds Rekordbox format strings,
                    // settings files and thousands of cached library paths.
                    // Only an existing file that the ANLZ parser accepts is a
                    // valid pointer-scan destination for this workflow.
                    let mut valid = Vec::new();
                    for (address, path) in matches {
                        if !path.ends_with(".DAT") { continue; }
                        let parsed = std::fs::read(&path).ok().is_some_and(|bytes| {
                            rekordcrate::anlz::ANLZ::read(&mut Cursor::new(bytes)).is_ok()
                        });
                        if parsed { valid.push((address, path)); }
                    }
                    for (address, path) in &valid { writeln!(output, "0x{address:X}\t{}", path.replace('\t', " ")).unwrap(); }
                    output.flush().unwrap();
                    println!("RKBX_ANLZ_SCAN\tcount={}\tfile={output_path}", valid.len());
                }
                Err(error) => { eprintln!("ANLZ scan failed: {}", error.detail.unwrap_or_default()); std::process::exit(1); }
            }
            true
        }
        Some("--filter-anlz-dat") => {
            use std::io::{BufRead, BufReader, BufWriter, Write};
            let (Some(input_path), Some(output_path)) = (args.get(2), args.get(3)) else { eprintln!("Usage: rkbx_link --filter-anlz-dat <input> <output>"); std::process::exit(2) };
            let input = BufReader::new(std::fs::File::open(input_path).unwrap_or_else(|e| { eprintln!("{e}"); std::process::exit(1) }));
            match MacMemory::new() {
                Ok(memory) => {
                    let mut output = BufWriter::new(std::fs::File::create(output_path).unwrap_or_else(|e| { eprintln!("{e}"); std::process::exit(1) }));
                    let mut count = 0usize;
                    for line in input.lines().map_while(Result::ok) {
                        let Some(raw) = line.split('\t').next() else { continue };
                        let Some(address) = usize::from_str_radix(raw.trim_start_matches("0x"), 16).ok() else { continue };
                        let Some(path) = memory.read_c_string(address, 1024) else { continue };
                        if path.ends_with(".DAT") && std::path::Path::new(&path).is_file() {
                            writeln!(output, "0x{address:X}\t{}", path.replace('\t', " ")).unwrap(); count += 1;
                        }
                    }
                    output.flush().unwrap();
                    println!("RKBX_ANLZ_FILTER\tcount={count}\tfile={output_path}");
                }
                Err(error) => { eprintln!("ANLZ filtering failed: {}", error.detail.unwrap_or_default()); std::process::exit(1); }
            }
            true
        }
        Some("--filter-exact-text") => {
            use std::io::{BufRead, BufReader, BufWriter, Write};
            let (Some(input_path), Some(text), Some(output_path)) = (args.get(2), args.get(3), args.get(4)) else {
                eprintln!("Usage: rkbx_link --filter-exact-text <address-file> <text> <output-file>");
                std::process::exit(2);
            };
            let input = std::fs::File::open(input_path).unwrap_or_else(|error| {
                eprintln!("Unable to open {input_path}: {error}"); std::process::exit(1);
            });
            let addresses: Vec<usize> = BufReader::new(input).lines().map_while(Result::ok)
                .filter_map(|line| usize::from_str_radix(line.trim().trim_start_matches("0x"), 16).ok()).collect();
            match MacMemory::new() {
                Ok(memory) => {
                    let retained = memory.filter_exact_byte_addresses(&addresses, text.as_bytes());
                    let file = std::fs::File::create(output_path).unwrap_or_else(|error| {
                        eprintln!("Unable to create {output_path}: {error}"); std::process::exit(1);
                    });
                    let mut output = BufWriter::new(file);
                    for address in &retained { writeln!(output, "0x{address:X}").unwrap(); }
                    output.flush().unwrap();
                    println!("RKBX_TEXT_FILTER\tcount={}\tfile={output_path}", retained.len());
                }
                Err(error) => {
                    eprintln!("Exact-text filtering failed: {}", error.detail.unwrap_or_default());
                    std::process::exit(1);
                }
            }
            true
        }
        Some("--scan-f32") => {
            let Some(target) = args.get(2).and_then(|value| value.parse::<f32>().ok()) else {
                eprintln!("Usage: rkbx_link --scan-f32 <value> [tolerance] [max-results]");
                std::process::exit(2);
            };
            let tolerance = args
                .get(3)
                .and_then(|value| value.parse::<f32>().ok())
                .unwrap_or(0.001);
            let max_matches = match args.get(4).map(String::as_str) {
                Some("all") => usize::MAX,
                Some(value) => value.parse::<usize>().unwrap_or(1_000).max(1),
                None => 1_000,
            };

            match MacMemory::new().and_then(|memory| {
                let base = memory.base_address;
                memory
                    .scan_f32(target, tolerance.abs(), max_matches)
                    .map(|matches| (base, matches))
            }) {
                Ok((base, matches)) => {
                    println!("RKBX_SCAN\tbase\t0x{base:X}\tmatches\t{}", matches.len());
                    for item in matches {
                        println!(
                            "RKBX_MATCH\t0x{:X}\tbase+0x{:X}\t{}",
                            item.address,
                            item.address.saturating_sub(base),
                            item.value
                        );
                    }
                }
                Err(error) => {
                    eprintln!("Memory scan failed: {}", error.detail.unwrap_or_default());
                    std::process::exit(1);
                }
            }
            true
        }
        Some("--scan-f32-batch") => {
            let Some(tolerance) = args.get(2).and_then(|value| value.parse::<f32>().ok()) else {
                eprintln!("Usage: rkbx_link --scan-f32-batch <tolerance> <value1> <value2> <value3> <value4>");
                std::process::exit(2);
            };
            let values: Vec<f32> = args.iter().skip(3).take(4).filter_map(|value| value.parse::<f32>().ok()).collect();
            if values.len() != 4 {
                eprintln!("Exactly four deck BPM values are required");
                std::process::exit(2);
            }
            match MacMemory::new() {
                Ok(memory) => {
                    println!("RKBX_BATCH_SCAN\tbase=0x{:X}\tdecks=4", memory.base_address);
                    for (deck, value) in values.iter().enumerate() {
                        match memory.scan_f32(*value, tolerance.abs(), usize::MAX) {
                            Ok(matches) => {
                                println!("RKBX_BATCH_DECK\tdeck={}\tvalue={}\tmatches={}", deck + 1, value, matches.len());
                                for item in matches {
                                    println!("RKBX_BATCH_MATCH\tdeck={}\taddress=0x{:X}\tvalue={}", deck + 1, item.address, item.value);
                                }
                            }
                            Err(error) => {
                                eprintln!("Deck {} Float scan failed: {}", deck + 1, error.detail.unwrap_or_default());
                                std::process::exit(1);
                            }
                        }
                    }
                }
                Err(error) => { eprintln!("Batch memory scan failed: {}", error.detail.unwrap_or_default()); std::process::exit(1); }
            }
            true
        }
        Some("--capture-u8-snapshot") => {
            let Some(output) = args.get(2) else { eprintln!("Usage: rkbx_link --capture-u8-snapshot <output-file>"); std::process::exit(2); };
            match MacMemory::new().and_then(|memory| memory.write_u8_snapshot(std::path::Path::new(output))) {
                Ok(chunks) => println!("RKBX_U8_SNAPSHOT\tchunks={chunks}\tpath={output}"),
                Err(error) => { eprintln!("UInt8 snapshot failed: {}", error.detail.unwrap_or_default()); std::process::exit(1); }
            }
            true
        }
        Some("--filter-u8-transition") => {
            let (Some(snapshot), Some(before), Some(after), Some(output)) = (
                args.get(2), args.get(3).and_then(|v| v.parse::<u8>().ok()),
                args.get(4).and_then(|v| v.parse::<u8>().ok()), args.get(5)
            ) else { eprintln!("Usage: rkbx_link --filter-u8-transition <snapshot> <before> <after> <output-file>"); std::process::exit(2); };
            match MacMemory::new().and_then(|memory| memory.filter_u8_snapshot_transition(std::path::Path::new(snapshot), before, after, std::path::Path::new(output))) {
                Ok(count) => println!("RKBX_U8_FILTER\tcount={count}\tpath={output}"),
                Err(error) => { eprintln!("UInt8 transition filter failed: {}", error.detail.unwrap_or_default()); std::process::exit(1); }
            }
            true
        }
        Some("--filter-u8-addresses") => {
            let (Some(input), Some(expected), Some(output)) = (
                args.get(2), args.get(3).and_then(|v| v.parse::<u8>().ok()), args.get(4)
            ) else { eprintln!("Usage: rkbx_link --filter-u8-addresses <input-file> <expected> <output-file>"); std::process::exit(2); };
            match MacMemory::new().and_then(|memory| memory.filter_u8_address_file(std::path::Path::new(input), expected, std::path::Path::new(output))) {
                Ok((count, sole)) => println!("RKBX_U8_FILTER\tcount={count}\taddress={}\tpath={output}", sole.map(|a| format!("0x{a:X}")).unwrap_or_default()),
                Err(error) => { eprintln!("UInt8 address filter failed: {}", error.detail.unwrap_or_default()); std::process::exit(1); }
            }
            true
        }
        Some("--check-f32-addresses") => {
            let Some(target) = args.get(2).and_then(|value| value.parse::<f32>().ok()) else {
                eprintln!("Usage: rkbx_link --check-f32-addresses <value> <tolerance> <hex-address>...");
                std::process::exit(2);
            };
            let tolerance = args
                .get(3)
                .and_then(|value| value.parse::<f32>().ok())
                .unwrap_or(0.01)
                .abs();
            let addresses: Vec<usize> = args
                .iter()
                .skip(4)
                .filter_map(|value| usize::from_str_radix(value.trim_start_matches("0x"), 16).ok())
                .collect();
            if addresses.is_empty() {
                eprintln!("No candidate addresses were supplied");
                std::process::exit(2);
            }
            match MacMemory::new() {
                Ok(memory) => {
                    for address in addresses {
                        if let Ok(bytes) = memory.read_bytes(address, std::mem::size_of::<f32>()) {
                            if let Ok(raw) = <[u8; 4]>::try_from(bytes.as_slice()) {
                                let value = f32::from_ne_bytes(raw);
                                if value.is_finite() && (value - target).abs() <= tolerance {
                                    println!("RKBX_MATCH\t0x{address:X}\tdirect\t{value}");
                                }
                            }
                        }
                    }
                }
                Err(error) => {
                    eprintln!("Memory check failed: {}", error.detail.unwrap_or_default());
                    std::process::exit(1);
                }
            }
            true
        }
        Some("--check-sample-motion") => {
            let addresses: Vec<usize> = args
                .iter()
                .skip(2)
                .filter_map(|value| usize::from_str_radix(value.trim_start_matches("0x"), 16).ok())
                .collect();
            if addresses.is_empty() {
                eprintln!("Usage: rkbx_link --check-sample-motion <bpm-hex-address>...");
                std::process::exit(2);
            }
            match MacMemory::new() {
                Ok(memory) => {
                    let first: Vec<(usize, Option<i64>)> = addresses
                        .iter()
                        .map(|address| {
                            let sample_address = address.saturating_sub(0x68);
                            let value = memory.read_bytes(sample_address, 8).ok()
                                .and_then(|bytes| <[u8; 8]>::try_from(bytes.as_slice()).ok())
                                .map(i64::from_ne_bytes);
                            (*address, value)
                        })
                        .collect();
                    std::thread::sleep(std::time::Duration::from_millis(400));
                    for (bpm_address, before) in first {
                        let sample_address = bpm_address.saturating_sub(0x68);
                        let after = memory.read_bytes(sample_address, 8).ok()
                            .and_then(|bytes| <[u8; 8]>::try_from(bytes.as_slice()).ok())
                            .map(i64::from_ne_bytes);
                        if let (Some(before), Some(after)) = (before, after) {
                            if before < 0 || after < 0 { continue; }
                            println!(
                                "RKBX_MOTION\t0x{bpm_address:X}\t0x{sample_address:X}\t{before}\t{after}\t{}",
                                after.saturating_sub(before)
                            );
                        }
                    }
                }
                Err(error) => {
                    eprintln!("Motion check failed: {}", error.detail.unwrap_or_default());
                    std::process::exit(1);
                }
            }
            true
        }
        Some("--resolve-deck-bpm-pair") => {
            use std::collections::{HashMap, HashSet};
            let Some(separator) = args.iter().position(|value| value == "--deck2") else {
                eprintln!("Usage: rkbx_link --resolve-deck-bpm-pair <deck1-address>... --deck2 <deck2-address>...");
                std::process::exit(2);
            };
            let deck1_bpms: HashSet<usize> = args[2..separator].iter()
                .filter_map(|value| usize::from_str_radix(value.trim_start_matches("0x"), 16).ok())
                .collect();
            let deck2_bpms: HashSet<usize> = args[separator + 1..].iter()
                .filter_map(|value| usize::from_str_radix(value.trim_start_matches("0x"), 16).ok())
                .collect();
            if deck1_bpms.is_empty() || deck2_bpms.is_empty() {
                eprintln!("Both decks require at least one candidate address");
                std::process::exit(2);
            }
            match MacMemory::new() {
                Ok(memory) => {
                    let bpm_objects: HashMap<usize, usize> = deck1_bpms.iter()
                        .chain(deck2_bpms.iter())
                        .map(|address| (address.saturating_sub(0x188), *address))
                        .collect();
                    let object_targets: HashSet<usize> = bpm_objects.keys().copied().collect();
                    let object_refs = memory.scan_pointer_targets(&object_targets, 20_000).unwrap_or_default();
                    println!(
                        "RKBX_RESOLVE_STAGE\tbpm_candidates\tdeck1={}\tdeck2={}\tobject_refs={}",
                        deck1_bpms.len(), deck2_bpms.len(), object_refs.len()
                    );
                    let mut deck_objects: HashMap<usize, usize> = HashMap::new();
                    for (location, object) in object_refs {
                        if let Some(bpm) = bpm_objects.get(&object) {
                            deck_objects.insert(location.saturating_sub(0x2C8), *bpm);
                        }
                    }
                    let deck_targets: HashSet<usize> = deck_objects.keys().copied().collect();
                    let deck_refs = memory.scan_pointer_targets(&deck_targets, 20_000).unwrap_or_default();
                    println!(
                        "RKBX_RESOLVE_STAGE\tdeck_objects\tobjects={}\tdeck_refs={}",
                        deck_objects.len(), deck_refs.len()
                    );
                    let mut deck2_parents = HashSet::new();
                    let mut deck1_locations = Vec::new();
                    for (location, deck_object) in &deck_refs {
                        if deck_objects.get(deck_object).is_some_and(|bpm| deck2_bpms.contains(bpm)) {
                            deck2_parents.insert((location.saturating_sub(8), *deck_objects.get(deck_object).unwrap()));
                        }
                    }
                    for (location, deck_object) in deck_refs {
                        if let Some((_, deck2_bpm)) = deck2_parents.iter().find(|(parent, _)| *parent == location) {
                            if let Some(bpm) = deck_objects.get(&deck_object) {
                                if deck1_bpms.contains(bpm) { deck1_locations.push((*bpm, *deck2_bpm, location)); }
                            }
                        }
                    }
                    println!(
                        "RKBX_RESOLVE_STAGE\tshared_parents\tdeck2_parents={}\tpairs={}",
                        deck2_parents.len(), deck1_locations.len()
                    );
                    let parent_targets: HashSet<usize> = deck1_locations.iter().map(|(_, _, parent)| *parent).collect();
                    let root_refs = memory.scan_pointer_targets(&parent_targets, 20_000).unwrap_or_default();
                    println!(
                        "RKBX_RESOLVE_STAGE\tmodule_roots\tparent_targets={}\troot_refs={}",
                        parent_targets.len(), root_refs.len()
                    );
                    let mut stable_pairs = 0usize;
                    for (deck1_bpm, deck2_bpm, parent) in deck1_locations {
                        for (root_location, root_value) in &root_refs {
                            if *root_value != parent || *root_location < memory.base_address { continue; }
                            let root_offset = *root_location - memory.base_address;
                            if root_offset > 0x1000_0000 { continue; }

                            let read_track = |deck_slot: usize, track_branch: usize| -> String {
                                let mut address = parent;
                                for offset in [deck_slot, 0x270, 0x38, track_branch, 0x28, 0xF0] {
                                    let Ok(bytes) = memory.read_bytes(address + offset, 8) else { return String::new() };
                                    let Ok(raw) = <[u8; 8]>::try_from(bytes.as_slice()) else { return String::new() };
                                    address = usize::from_ne_bytes(raw);
                                }
                                memory.read_bytes(address + 6, 200).ok()
                                    .map(|bytes| bytes.into_iter().take_while(|byte| *byte != 0).collect::<Vec<_>>())
                                    .and_then(|bytes| String::from_utf8(bytes).ok())
                                    .unwrap_or_default()
                                    .replace(['\t', '\n', '\r'], " | ")
                            };
                            let deck1_track = read_track(0, 0x88);
                            let deck2_track = read_track(8, 0x70);
                            stable_pairs += 1;
                            println!(
                                "RKBX_STABLE_PAIR\t0x{deck1_bpm:X}\t0x{deck2_bpm:X}\troot+0x{root_offset:X}\t{deck1_track}\t{deck2_track}"
                            );
                        }
                    }
                    println!("RKBX_RESOLVE_STAGE\tcomplete\tstable_pairs={stable_pairs}");
                }
                Err(error) => {
                    eprintln!("Pointer resolution failed: {}", error.detail.unwrap_or_default());
                    std::process::exit(1);
                }
            }
            true
        }
        Some("--resolve-common-deck-root") => {
            use std::collections::{HashMap, HashSet};
            let markers = ["--deck2", "--deck3", "--deck4"];
            let Some(deck2_at) = args.iter().position(|value| value == markers[0]) else {
                eprintln!("Usage: rkbx_link --resolve-common-deck-root <deck1-address>... --deck2 <addresses>... --deck3 <addresses>... --deck4 <addresses>...");
                std::process::exit(2);
            };
            let Some(deck3_at) = args.iter().position(|value| value == markers[1]) else {
                eprintln!("Missing --deck3 candidates"); std::process::exit(2);
            };
            let Some(deck4_at) = args.iter().position(|value| value == markers[2]) else {
                eprintln!("Missing --deck4 candidates"); std::process::exit(2);
            };
            let parse = |values: &[String]| -> HashSet<usize> {
                values.iter().filter_map(|value| usize::from_str_radix(value.trim_start_matches("0x"), 16).ok()).collect()
            };
            let decks = [
                parse(&args[2..deck2_at]),
                parse(&args[deck2_at + 1..deck3_at]),
                parse(&args[deck3_at + 1..deck4_at]),
                parse(&args[deck4_at + 1..]),
            ];
            if decks.iter().any(HashSet::is_empty) {
                eprintln!("Every deck requires at least one retained BPM address");
                std::process::exit(2);
            }
            match MacMemory::new() {
                Ok(memory) => {
                    let mut bpm_to_deck = HashMap::<usize, usize>::new();
                    for (deck, addresses) in decks.iter().enumerate() {
                        for address in addresses { bpm_to_deck.insert(*address, deck); }
                    }
                    let bpm_objects: HashMap<usize, usize> = bpm_to_deck.keys()
                        .map(|address| (address.saturating_sub(0x188), *address)).collect();
                    let object_targets: HashSet<usize> = bpm_objects.keys().copied().collect();
                    let object_refs = memory.scan_pointer_targets(&object_targets, usize::MAX).unwrap_or_default();
                    let mut deck_objects = HashMap::<usize, usize>::new();
                    for (location, object) in object_refs {
                        if let Some(bpm) = bpm_objects.get(&object) {
                            deck_objects.insert(location.saturating_sub(0x2C8), *bpm);
                        }
                    }
                    let deck_targets: HashSet<usize> = deck_objects.keys().copied().collect();
                    let deck_refs = memory.scan_pointer_targets(&deck_targets, usize::MAX).unwrap_or_default();
                    let selectors = [0usize, 0x8, 0x10, 0x18];
                    let mut parents = HashMap::<usize, [Option<usize>; 4]>::new();
                    for (location, deck_object) in deck_refs {
                        let Some(bpm) = deck_objects.get(&deck_object).copied() else { continue };
                        let Some(deck) = bpm_to_deck.get(&bpm).copied() else { continue };
                        let Some(parent) = location.checked_sub(selectors[deck]) else { continue };
                        parents.entry(parent).or_insert([None; 4])[deck] = Some(bpm);
                    }
                    let complete_parents: HashMap<usize, [Option<usize>; 4]> = parents.into_iter()
                        .filter(|(_, bpms)| bpms.iter().all(Option::is_some)).collect();
                    let parent_targets: HashSet<usize> = complete_parents.keys().copied().collect();
                    let root_refs = memory.scan_pointer_targets(&parent_targets, usize::MAX).unwrap_or_default();
                    let (module_start, module_end) = memory.main_module_range().unwrap_or((memory.base_address, memory.base_address));
                    let mut emitted = 0usize;
                    for (root_location, parent) in root_refs {
                        if root_location < module_start || root_location >= module_end { continue; }
                        let Some(bpms) = complete_parents.get(&parent) else { continue };
                        let root = root_location.saturating_sub(memory.base_address);
                        println!(
                            "RKBX_COMMON_ROOT\troot+0x{root:X}\tdeck1=0x{:X}\tdeck2=0x{:X}\tdeck3=0x{:X}\tdeck4=0x{:X}\tpath=2C8 188",
                            bpms[0].unwrap(), bpms[1].unwrap(), bpms[2].unwrap(), bpms[3].unwrap()
                        );
                        emitted += 1;
                    }
                    println!("RKBX_COMMON_COMPLETE\troots={emitted}\tbpm_objects={}\tdeck_objects={}\tparents={}", bpm_objects.len(), deck_objects.len(), complete_parents.len());
                }
                Err(error) => {
                    eprintln!("Common deck-root resolution failed: {}", error.detail.unwrap_or_default());
                    std::process::exit(1);
                }
            }
            true
        }
        Some("--validate-common-deck-root") => {
            let Some(root) = args.get(2).and_then(|value| {
                usize::from_str_radix(value.trim_start_matches("root+0x").trim_start_matches("0x"), 16).ok()
            }) else {
                eprintln!("Usage: rkbx_link --validate-common-deck-root <root-offset> <deck1-bpm> <deck2-bpm> <deck3-bpm> <deck4-bpm> [tolerance]");
                std::process::exit(2);
            };
            let expected: Vec<f32> = args.iter().skip(3).take(4).filter_map(|value| value.parse().ok()).collect();
            if expected.len() != 4 { eprintln!("Four expected BPM values are required"); std::process::exit(2); }
            let tolerance = args.get(7).and_then(|value| value.parse::<f32>().ok()).unwrap_or(0.01).abs();
            match MacMemory::new() {
                Ok(memory) => {
                    let read_ptr = |address: usize| -> Option<usize> {
                        memory.read_bytes(address, 8).ok()
                            .and_then(|bytes| <[u8; 8]>::try_from(bytes).ok()).map(usize::from_ne_bytes)
                    };
                    let Some(parent) = read_ptr(memory.base_address.saturating_add(root)) else {
                        eprintln!("The common root is unreadable after restart"); std::process::exit(1);
                    };
                    let selectors = [0usize, 0x8, 0x10, 0x18];
                    let mut matched = 0usize;
                    for deck in 0..4 {
                        let value = read_ptr(parent + selectors[deck])
                            .and_then(|deck_object| read_ptr(deck_object + 0x2C8))
                            .and_then(|bpm_object| memory.read_bytes(bpm_object + 0x188, 4).ok())
                            .and_then(|bytes| <[u8; 4]>::try_from(bytes).ok()).map(f32::from_ne_bytes);
                        let valid = value.is_some_and(|value| value.is_finite() && (value - expected[deck]).abs() <= tolerance);
                        if valid { matched += 1; }
                        println!("RKBX_COMMON_DECK\tdeck={}\texpected={}\tvalue={}\tmatch={valid}", deck + 1, expected[deck], value.map(|v| v.to_string()).unwrap_or_default());
                    }
                    println!("RKBX_COMMON_VALIDATION\tmatched={matched}\troot=root+0x{root:X}");
                    if matched != 4 { std::process::exit(1); }
                }
                Err(error) => {
                    eprintln!("Common-root validation failed: {}", error.detail.unwrap_or_default());
                    std::process::exit(1);
                }
            }
            true
        }
        Some("--find-common-deck-path") => {
            use std::collections::HashMap;
            use std::io::{BufRead, BufReader};
            let Some(input_path) = args.get(2).map(std::path::PathBuf::from) else {
                eprintln!("Usage: rkbx_link --find-common-deck-path <pointer-file> <deck1-bpm> <deck2-bpm> <deck3-bpm> <deck4-bpm> [tolerance]");
                std::process::exit(2);
            };
            let expected: Vec<f32> = args.iter().skip(3).take(4).filter_map(|value| value.parse().ok()).collect();
            if expected.len() != 4 { eprintln!("Four expected deck BPM values are required"); std::process::exit(2); }
            let tolerance = args.get(7).and_then(|value| value.parse::<f32>().ok()).unwrap_or(0.01).abs();
            match MacMemory::new() {
                Ok(memory) => {
                    let input = BufReader::new(std::fs::File::open(&input_path).unwrap_or_else(|error| {
                        eprintln!("Unable to open {}: {error}", input_path.display()); std::process::exit(1);
                    }));
                    let read_value = |root: usize, offsets: &[usize]| -> Option<(usize, f32)> {
                        if offsets.is_empty() { return None; }
                        let bytes = memory.read_bytes(memory.base_address + root, 8).ok()?;
                        let mut address = usize::from_ne_bytes(bytes.as_slice().try_into().ok()?);
                        for offset in &offsets[..offsets.len() - 1] {
                            let bytes = memory.read_bytes(address.saturating_add(*offset), 8).ok()?;
                            address = usize::from_ne_bytes(bytes.as_slice().try_into().ok()?);
                        }
                        let final_address = address.saturating_add(offsets[offsets.len() - 1]);
                        let bytes = memory.read_bytes(final_address, 4).ok()?;
                        Some((final_address, f32::from_ne_bytes(bytes.as_slice().try_into().ok()?)))
                    };
                    let selectors = [0usize, 0x8, 0x10, 0x18];
                    // Several pointer chains may be aliases for the exact same
                    // four live deck addresses. Cheat Engine keeps those paths,
                    // but they are one memory structure for calibration. Group
                    // by the four resolved destinations, then prefer the
                    // documented shortest path with the smallest offsets.
                    let mut structures: HashMap<[usize; 4], (usize, usize, Vec<usize>, [f32; 4])> = HashMap::new();
                    let mut tested_paths = 0usize;
                    for line in input.lines().map_while(Result::ok) {
                        let fields: Vec<&str> = line.split('\t').collect();
                        if fields.len() != 3 || fields[0] != "PATH" { continue; }
                        let Some(root) = fields[1].strip_prefix("root+0x").and_then(|value| usize::from_str_radix(value, 16).ok()) else { continue };
                        let offsets: Vec<usize> = fields[2].split_whitespace().filter_map(|value| usize::from_str_radix(value, 16).ok()).collect();
                        if offsets.len() < 2 { continue; }
                        tested_paths += 1;
                        // The final element is the value offset. Test every
                        // pointer level before it as the documented deck-slot
                        // position, and retain it only if all four live BPMs
                        // prove the 0/8/10/18 relationship.
                        for selector_index in 0..offsets.len() - 1 {
                            let mut addresses = [0usize; 4];
                            let mut values = [0f32; 4];
                            let mut valid = true;
                            for deck in 0..4 {
                                let mut candidate = offsets.clone();
                                candidate[selector_index] = selectors[deck];
                                let Some((address, value)) = read_value(root, &candidate) else { valid = false; break };
                                if !value.is_finite() || (value - expected[deck]).abs() > tolerance { valid = false; break; }
                                addresses[deck] = address;
                                values[deck] = value;
                            }
                            if !valid { continue; }
                            let candidate_rank = (offsets.len(), offsets.iter().copied().sum::<usize>());
                            let replace = structures.get(&addresses).is_none_or(|(_, _, existing, _)| {
                                candidate_rank < (existing.len(), existing.iter().copied().sum::<usize>())
                            });
                            if replace { structures.insert(addresses, (root, selector_index, offsets.clone(), values)); }
                        }
                    }
                    for (addresses, (root, selector_index, offsets, values)) in &structures {
                        println!(
                            "RKBX_COMMON_PATH\troot+0x{root:X}\tselector_index={selector_index}\toffsets={}\tdeck1=0x{:X}\tdeck2=0x{:X}\tdeck3=0x{:X}\tdeck4=0x{:X}\tvalues={:.5},{:.5},{:.5},{:.5}",
                            offsets.iter().map(|offset| format!("{offset:X}")).collect::<Vec<_>>().join(" "),
                            addresses[0], addresses[1], addresses[2], addresses[3], values[0], values[1], values[2], values[3]
                        );
                    }
                    println!("RKBX_COMMON_PATH_COMPLETE\tpaths={}\traw_aliases_tested={tested_paths}", structures.len());
                }
                Err(error) => { eprintln!("Common deck-path analysis failed: {}", error.detail.unwrap_or_default()); std::process::exit(1); }
            }
            true
        }
        Some("--pointer-scan-file") => {
            use std::collections::{HashMap, HashSet};
            use std::io::{BufWriter, Write};
            if args.len() < 4 {
                eprintln!("Usage: rkbx_link --pointer-scan-file <hex-address>... <output-file>");
                std::process::exit(2);
            }
            let output_path = std::path::PathBuf::from(args.last().unwrap());
            let initial_targets: Vec<usize> = args[2..args.len() - 1].iter()
                .filter_map(|value| usize::from_str_radix(value.trim_start_matches("0x"), 16).ok())
                .collect();
            if initial_targets.is_empty() {
                eprintln!("At least one hexadecimal candidate address is required");
                std::process::exit(2);
            }
            let partial_path = output_path.with_extension("partial");
            match MacMemory::new() {
                Ok(memory) => {
                    let (module_start, module_end) = memory.main_module_range().unwrap_or_else(|error| {
                        eprintln!("Unable to resolve the Rekordbox module range: {}", error.detail.unwrap_or_default());
                        std::process::exit(1);
                    });
                    let file = std::fs::File::create(&partial_path).unwrap_or_else(|error| {
                        eprintln!("Unable to create {}: {error}", partial_path.display());
                        std::process::exit(1);
                    });
                    let mut writer = BufWriter::new(file);
                    writeln!(writer, "RKBX_POINTER_LIST\t1").unwrap();
                    writeln!(writer, "TARGETS\t{}", initial_targets.iter()
                        .map(|target| format!("0x{target:X}"))
                        .collect::<Vec<_>>().join(" ")).unwrap();
                    writeln!(writer, "SETTINGS\tmax_offset=4095\tmax_level=4\tmax_offsets_per_node=16").unwrap();

                    let mut frontier: Vec<(usize, Vec<usize>)> = initial_targets.iter()
                        .map(|target| (*target, Vec::new())).collect();
                    let mut path_count = 0usize;
                    for depth in 1..=4usize {
                        let targets: Vec<usize> = frontier.iter().map(|(address, _)| *address).collect();
                        let mut references = memory.scan_pointer_ranges(&targets, 4095, usize::MAX)
                            .unwrap_or_default();
                        references.sort_unstable_by_key(|item| (item.target, item.offset, item.location));

                        // Reproduce Cheat Engine's documented maximum of 16
                        // different offsets for each reverse-scan node. Every
                        // pointer location using one of those offsets is kept.
                        let mut offsets_by_target: HashMap<usize, HashSet<usize>> = HashMap::new();
                        references.retain(|item| {
                            let offsets = offsets_by_target.entry(item.target).or_default();
                            offsets.contains(&item.offset) || offsets.len() < 16 && offsets.insert(item.offset)
                        });
                        println!(
                            "RKBX_POINTER_STAGE\tdepth={depth}\ttargets={}\treferences={}",
                            targets.len(), references.len()
                        );

                        let paths_by_target: HashMap<usize, Vec<Vec<usize>>> = frontier.iter().fold(
                            HashMap::new(),
                            |mut map, (address, path)| {
                                map.entry(*address).or_insert_with(Vec::new).push(path.clone());
                                map
                            },
                        );
                        let mut next = Vec::new();
                        let mut unique_next = HashSet::new();
                        for reference in references {
                            let Some(paths) = paths_by_target.get(&reference.target) else { continue };
                            for path in paths {
                                let mut offsets = Vec::with_capacity(path.len() + 1);
                                offsets.push(reference.offset);
                                offsets.extend_from_slice(path);
                                if reference.location >= module_start && reference.location < module_end {
                                    let root = reference.location - memory.base_address;
                                    let chain = offsets.iter()
                                        .map(|offset| format!("{offset:X}"))
                                        .collect::<Vec<_>>()
                                        .join(" ");
                                    writeln!(writer, "PATH\troot+0x{root:X}\t{chain}").unwrap();
                                    path_count += 1;
                                } else if depth < 4 && unique_next.insert((reference.location, offsets.clone())) {
                                    next.push((reference.location, offsets));
                                }
                            }
                        }
                        writer.flush().unwrap();
                        frontier = next;
                        if frontier.is_empty() { break; }
                    }
                    writeln!(writer, "COMPLETE\tpaths={path_count}").unwrap();
                    writer.flush().unwrap();
                    drop(writer);
                    std::fs::rename(&partial_path, &output_path).unwrap_or_else(|error| {
                        eprintln!("Unable to finalize {}: {error}", output_path.display());
                        std::process::exit(1);
                    });
                    println!("RKBX_POINTER_COMPLETE\tpaths={path_count}\tfile={}", output_path.display());
                }
                Err(error) => {
                    eprintln!("Pointer scan failed: {}", error.detail.unwrap_or_default());
                    std::process::exit(1);
                }
            }
            true
        }
        Some("--rescan-pointer-file") => {
            use std::io::{BufRead, BufReader, BufWriter, Write};
            let (Some(input_path), Some(output_path), Some(target)) = (
                args.get(2).map(std::path::PathBuf::from),
                args.get(3).map(std::path::PathBuf::from),
                args.get(4).and_then(|value| value.parse::<f32>().ok()),
            ) else {
                eprintln!("Usage: rkbx_link --rescan-pointer-file <input> <output> <float-value> [tolerance]");
                std::process::exit(2);
            };
            let tolerance = args.get(5).and_then(|value| value.parse::<f32>().ok()).unwrap_or(0.01).abs();
            let partial_path = output_path.with_extension("partial");
            match MacMemory::new() {
                Ok(memory) => {
                    let input = BufReader::new(std::fs::File::open(&input_path).unwrap_or_else(|error| {
                        eprintln!("Unable to open {}: {error}", input_path.display());
                        std::process::exit(1);
                    }));
                    let mut output = BufWriter::new(std::fs::File::create(&partial_path).unwrap_or_else(|error| {
                        eprintln!("Unable to create {}: {error}", partial_path.display());
                        std::process::exit(1);
                    }));
                    writeln!(output, "RKBX_POINTER_LIST\t1").unwrap();
                    writeln!(output, "RESCAN\tvalue={target}\ttolerance={tolerance}").unwrap();
                    writeln!(output, "SETTINGS\tmode=value_to_find\ttype=Float").unwrap();
                    let mut tested = 0usize;
                    let mut valid = 0usize;
                    let mut best_path: Option<(usize, usize, String)> = None;
                    for line in input.lines().map_while(Result::ok) {
                        let fields: Vec<&str> = line.split('\t').collect();
                        if fields.len() != 3 || fields[0] != "PATH" { continue; }
                        tested += 1;
                        let Some(root) = fields[1].strip_prefix("root+0x")
                            .and_then(|value| usize::from_str_radix(value, 16).ok()) else { continue };
                        let offsets: Vec<usize> = fields[2].split_whitespace()
                            .filter_map(|value| usize::from_str_radix(value, 16).ok()).collect();
                        if offsets.is_empty() { continue; }
                        let Ok(bytes) = memory.read_bytes(memory.base_address + root, 8) else { continue };
                        let Ok(raw) = <[u8; 8]>::try_from(bytes.as_slice()) else { continue };
                        let mut address = usize::from_ne_bytes(raw);
                        let mut failed = false;
                        for offset in &offsets[..offsets.len() - 1] {
                            let Ok(bytes) = memory.read_bytes(address.saturating_add(*offset), 8) else { failed = true; break };
                            let Ok(raw) = <[u8; 8]>::try_from(bytes.as_slice()) else { failed = true; break };
                            address = usize::from_ne_bytes(raw);
                        }
                        if failed { continue; }
                        let final_address = address.saturating_add(offsets[offsets.len() - 1]);
                        let Ok(bytes) = memory.read_bytes(final_address, 4) else { continue };
                        let Ok(raw) = <[u8; 4]>::try_from(bytes.as_slice()) else { continue };
                        let value = f32::from_ne_bytes(raw);
                        if value.is_finite() && (value - target).abs() <= tolerance {
                            writeln!(output, "{line}").unwrap();
                            valid += 1;
                            let score = (offsets.len(), offsets.iter().sum::<usize>());
                            if best_path.as_ref().is_none_or(|best| score < (best.0, best.1)) {
                                best_path = Some((score.0, score.1, line.clone()));
                            }
                        }
                    }
                    writeln!(output, "COMPLETE\tpaths={valid}\ttested={tested}").unwrap();
                    output.flush().unwrap();
                    drop(output);
                    std::fs::rename(&partial_path, &output_path).unwrap_or_else(|error| {
                        eprintln!("Unable to finalize {}: {error}", output_path.display());
                        std::process::exit(1);
                    });
                    if let Some((_, _, path)) = best_path {
                        println!("RKBX_BEST_PATH\t{path}");
                    }
                    println!("RKBX_RESCAN_COMPLETE\tvalid={valid}\ttested={tested}\tfile={}", output_path.display());
                }
                Err(error) => {
                    eprintln!("Pointer rescan failed: {}", error.detail.unwrap_or_default());
                    std::process::exit(1);
                }
            }
            true
        }
        Some("--rescan-pointer-file-to-addresses") => {
            use std::collections::HashSet;
            use std::io::{BufRead, BufReader, BufWriter, Write};
            let (Some(input_path), Some(output_path), Some(address_path)) = (
                args.get(2).map(std::path::PathBuf::from),
                args.get(3).map(std::path::PathBuf::from),
                args.get(4).map(std::path::PathBuf::from),
            ) else {
                eprintln!("Usage: rkbx_link --rescan-pointer-file-to-addresses <input> <output> <address-file>");
                std::process::exit(2);
            };
            let targets: HashSet<usize> = BufReader::new(std::fs::File::open(&address_path).unwrap_or_else(|error| {
                eprintln!("Unable to open {}: {error}", address_path.display()); std::process::exit(1);
            })).lines().map_while(Result::ok).filter_map(|line| {
                line.split('\t').next().and_then(|value| usize::from_str_radix(value.trim().trim_start_matches("0x"), 16).ok())
            }).collect();
            if targets.is_empty() { eprintln!("The new value scan produced no destination address"); std::process::exit(1); }
            match MacMemory::new() {
                Ok(memory) => {
                    let input = BufReader::new(std::fs::File::open(&input_path).unwrap_or_else(|error| { eprintln!("{error}"); std::process::exit(1) }));
                    let partial = output_path.with_extension("partial");
                    let mut output = BufWriter::new(std::fs::File::create(&partial).unwrap_or_else(|error| { eprintln!("{error}"); std::process::exit(1) }));
                    writeln!(output, "RKBX_POINTER_LIST\t1").unwrap();
                    writeln!(output, "RESCAN\tmode=new_exact_address\ttargets={}", targets.len()).unwrap();
                    let mut tested = 0usize; let mut valid = 0usize;
                    let mut best: Option<(usize, usize, String, usize)> = None;
                    for line in input.lines().map_while(Result::ok) {
                        let fields: Vec<&str> = line.split('\t').collect();
                        if fields.len() != 3 || fields[0] != "PATH" { continue; }
                        tested += 1;
                        let Some(root) = fields[1].strip_prefix("root+0x").and_then(|value| usize::from_str_radix(value, 16).ok()) else { continue };
                        let offsets: Vec<usize> = fields[2].split_whitespace().filter_map(|value| usize::from_str_radix(value, 16).ok()).collect();
                        if offsets.is_empty() { continue; }
                        let Some(mut address) = memory.read_bytes(memory.base_address + root, 8).ok()
                            .and_then(|bytes| <[u8; 8]>::try_from(bytes).ok()).map(usize::from_ne_bytes) else { continue };
                        let mut failed = false;
                        for offset in &offsets[..offsets.len() - 1] {
                            let Some(next) = memory.read_bytes(address.saturating_add(*offset), 8).ok()
                                .and_then(|bytes| <[u8; 8]>::try_from(bytes).ok()).map(usize::from_ne_bytes) else { failed = true; break };
                            address = next;
                        }
                        if failed { continue; }
                        let final_address = address.saturating_add(offsets[offsets.len() - 1]);
                        if targets.contains(&final_address) {
                            writeln!(output, "{line}").unwrap(); valid += 1;
                            let score = (offsets.len(), offsets.iter().sum::<usize>());
                            if best.as_ref().is_none_or(|item| score < (item.0, item.1)) { best = Some((score.0, score.1, line.clone(), final_address)); }
                        }
                    }
                    writeln!(output, "COMPLETE\tpaths={valid}\ttested={tested}").unwrap(); output.flush().unwrap(); drop(output);
                    std::fs::rename(&partial, &output_path).unwrap_or_else(|error| { eprintln!("{error}"); std::process::exit(1) });
                    if let Some((_, _, path, address)) = best { println!("RKBX_ADDRESS_BEST_PATH\t{path}\taddress=0x{address:X}"); }
                    println!("RKBX_ADDRESS_RESCAN_COMPLETE\tvalid={valid}\ttested={tested}\ttargets={}\tfile={}", targets.len(), output_path.display());
                }
                Err(error) => { eprintln!("Address pointer rescan failed: {}", error.detail.unwrap_or_default()); std::process::exit(1); }
            }
            true
        }
        Some("--rescan-u8-pointer-file") => {
            use std::io::{BufRead, BufReader, BufWriter, Write};
            let (Some(input_path), Some(output_path), Some(target)) = (
                args.get(2).map(std::path::PathBuf::from), args.get(3).map(std::path::PathBuf::from),
                args.get(4).and_then(|value| value.parse::<u8>().ok())
            ) else { eprintln!("Usage: rkbx_link --rescan-u8-pointer-file <input> <output> <0..3>"); std::process::exit(2); };
            match MacMemory::new() {
                Ok(memory) => {
                    let input = BufReader::new(std::fs::File::open(&input_path).unwrap_or_else(|e| { eprintln!("{e}"); std::process::exit(1) }));
                    let mut output = BufWriter::new(std::fs::File::create(&output_path).unwrap_or_else(|e| { eprintln!("{e}"); std::process::exit(1) }));
                    writeln!(output, "RKBX_POINTER_LIST\t1").unwrap();
                    writeln!(output, "RESCAN\tvalue={target}\ttype=UInt8").unwrap();
                    writeln!(output, "SETTINGS\tmode=value_to_find\ttype=UInt8").unwrap();
                    let mut tested = 0usize; let mut valid = 0usize;
                    let mut best_path: Option<(usize, usize, String)> = None;
                    for line in input.lines().map_while(Result::ok) {
                        let fields: Vec<&str> = line.split('\t').collect();
                        if fields.len() != 3 || fields[0] != "PATH" { continue; }
                        tested += 1;
                        let Some(root) = fields[1].strip_prefix("root+0x").and_then(|v| usize::from_str_radix(v, 16).ok()) else { continue };
                        let offsets: Vec<usize> = fields[2].split_whitespace().filter_map(|v| usize::from_str_radix(v, 16).ok()).collect();
                        if offsets.is_empty() { continue; }
                        let Ok(bytes) = memory.read_bytes(memory.base_address + root, 8) else { continue };
                        let Ok(raw) = <[u8; 8]>::try_from(bytes.as_slice()) else { continue };
                        let mut address = usize::from_ne_bytes(raw); let mut failed = false;
                        for offset in &offsets[..offsets.len() - 1] {
                            let Ok(bytes) = memory.read_bytes(address.saturating_add(*offset), 8) else { failed = true; break };
                            let Ok(raw) = <[u8; 8]>::try_from(bytes.as_slice()) else { failed = true; break };
                            address = usize::from_ne_bytes(raw);
                        }
                        if failed { continue; }
                        let final_address = address.saturating_add(offsets[offsets.len() - 1]);
                        if memory.read_bytes(final_address, 1).ok().and_then(|b| b.first().copied()) == Some(target) {
                            writeln!(output, "{line}").unwrap(); valid += 1;
                            let score = (offsets.len(), offsets.iter().sum::<usize>());
                            if best_path.as_ref().is_none_or(|best| score < (best.0, best.1)) {
                                best_path = Some((score.0, score.1, line.clone()));
                            }
                        }
                    }
                    writeln!(output, "COMPLETE\tpaths={valid}\ttested={tested}").unwrap(); output.flush().unwrap();
                    if let Some((_, _, path)) = best_path { println!("RKBX_U8_BEST_PATH\t{path}"); }
                    println!("RKBX_U8_RESCAN_COMPLETE\tvalid={valid}\ttested={tested}\tfile={}", output_path.display());
                }
                Err(error) => { eprintln!("UInt8 pointer rescan failed: {}", error.detail.unwrap_or_default()); std::process::exit(1); }
            }
            true
        }
        Some("--rescan-text-pointer-file") => {
            use std::io::{BufRead, BufReader, BufWriter, Write};
            let (Some(input_path), Some(output_path), Some(text)) = (
                args.get(2).map(std::path::PathBuf::from),
                args.get(3).map(std::path::PathBuf::from),
                args.get(4),
            ) else {
                eprintln!("Usage: rkbx_link --rescan-text-pointer-file <input> <output> <exact-text>");
                std::process::exit(2);
            };
            match MacMemory::new() {
                Ok(memory) => {
                    let input = BufReader::new(std::fs::File::open(&input_path).unwrap_or_else(|e| { eprintln!("{e}"); std::process::exit(1) }));
                    let mut output = BufWriter::new(std::fs::File::create(&output_path).unwrap_or_else(|e| { eprintln!("{e}"); std::process::exit(1) }));
                    writeln!(output, "RKBX_POINTER_LIST\t1").unwrap();
                    writeln!(output, "RESCAN\ttype=Exact UTF-8 text").unwrap();
                    let mut tested = 0usize; let mut valid = 0usize;
                    let mut best_path: Option<(usize, usize, String, usize)> = None;
                    for line in input.lines().map_while(Result::ok) {
                        let fields: Vec<&str> = line.split('\t').collect();
                        if fields.len() != 3 || fields[0] != "PATH" { continue; }
                        tested += 1;
                        let Some(root) = fields[1].strip_prefix("root+0x").and_then(|v| usize::from_str_radix(v, 16).ok()) else { continue };
                        let offsets: Vec<usize> = fields[2].split_whitespace().filter_map(|v| usize::from_str_radix(v, 16).ok()).collect();
                        if offsets.is_empty() { continue; }
                        let Some(mut address) = memory.read_bytes(memory.base_address + root, 8).ok()
                            .and_then(|b| <[u8; 8]>::try_from(b).ok()).map(usize::from_ne_bytes) else { continue };
                        let mut failed = false;
                        for offset in &offsets[..offsets.len() - 1] {
                            let Some(next) = memory.read_bytes(address.saturating_add(*offset), 8).ok()
                                .and_then(|b| <[u8; 8]>::try_from(b).ok()).map(usize::from_ne_bytes) else { failed = true; break };
                            address = next;
                        }
                        if failed { continue; }
                        let final_address = address.saturating_add(offsets[offsets.len() - 1]);
                        if memory.read_bytes(final_address, text.len()).is_ok_and(|bytes| bytes == text.as_bytes()) {
                            writeln!(output, "{line}").unwrap(); valid += 1;
                            let score = (offsets.len(), offsets.iter().sum::<usize>());
                            if best_path.as_ref().is_none_or(|best| score < (best.0, best.1)) {
                                best_path = Some((score.0, score.1, line.clone(), final_address));
                            }
                        }
                    }
                    writeln!(output, "COMPLETE\tpaths={valid}\ttested={tested}").unwrap(); output.flush().unwrap();
                    if let Some((_, _, path, address)) = best_path { println!("RKBX_TEXT_BEST_PATH\t{path}\taddress=0x{address:X}"); }
                    println!("RKBX_TEXT_RESCAN_COMPLETE\tvalid={valid}\ttested={tested}\tfile={}", output_path.display());
                }
                Err(error) => { eprintln!("Text pointer rescan failed: {}", error.detail.unwrap_or_default()); std::process::exit(1); }
            }
            true
        }
        Some("--rescan-anlz-pointer-file") => {
            use std::io::{BufRead, BufReader, BufWriter, Cursor, Write};
            let (Some(input_path), Some(output_path)) = (args.get(2), args.get(3)) else {
                eprintln!("Usage: rkbx_link --rescan-anlz-pointer-file <input> <output>"); std::process::exit(2)
            };
            match MacMemory::new() {
                Ok(memory) => {
                    let input = BufReader::new(std::fs::File::open(input_path).unwrap_or_else(|e| { eprintln!("{e}"); std::process::exit(1) }));
                    let mut output = BufWriter::new(std::fs::File::create(output_path).unwrap_or_else(|e| { eprintln!("{e}"); std::process::exit(1) }));
                    writeln!(output, "RKBX_POINTER_LIST\t1").unwrap(); writeln!(output, "RESCAN\ttype=Parsed ANLZ DAT path").unwrap();
                    let mut tested = 0usize; let mut valid = 0usize; let mut best: Option<(usize, usize, String, usize, String)> = None;
                    for line in input.lines().map_while(Result::ok) {
                        let fields: Vec<&str> = line.split('\t').collect(); if fields.len() != 3 || fields[0] != "PATH" { continue; } tested += 1;
                        let Some(root) = fields[1].strip_prefix("root+0x").and_then(|v| usize::from_str_radix(v, 16).ok()) else { continue };
                        let offsets: Vec<usize> = fields[2].split_whitespace().filter_map(|v| usize::from_str_radix(v, 16).ok()).collect(); if offsets.is_empty() { continue; }
                        let Some(mut address) = memory.read_bytes(memory.base_address + root, 8).ok().and_then(|b| <[u8;8]>::try_from(b).ok()).map(usize::from_ne_bytes) else { continue };
                        let mut failed = false;
                        for offset in &offsets[..offsets.len()-1] {
                            let Some(next) = memory.read_bytes(address.saturating_add(*offset), 8).ok().and_then(|b| <[u8;8]>::try_from(b).ok()).map(usize::from_ne_bytes) else { failed=true; break };
                            address = next;
                        }
                        if failed { continue; } let final_address = address.saturating_add(offsets[offsets.len()-1]);
                        let Some(path) = memory.read_c_string(final_address, 1024) else { continue };
                        let parsed = path.ends_with(".DAT") && std::fs::read(&path).ok().is_some_and(|bytes| rekordcrate::anlz::ANLZ::read(&mut Cursor::new(bytes)).is_ok());
                        if parsed {
                            writeln!(output, "{line}").unwrap(); valid += 1; let score=(offsets.len(), offsets.iter().sum::<usize>());
                            if best.as_ref().is_none_or(|b| score < (b.0,b.1)) { best=Some((score.0,score.1,line.clone(),final_address,path)); }
                        }
                    }
                    writeln!(output, "COMPLETE\tpaths={valid}\ttested={tested}").unwrap(); output.flush().unwrap();
                    if let Some((_,_,path,address,value))=best { println!("RKBX_ANLZ_BEST_PATH\t{path}\taddress=0x{address:X}\tvalue={}", value.replace('\t'," ")); }
                    println!("RKBX_ANLZ_RESCAN_COMPLETE\tvalid={valid}\ttested={tested}\tfile={output_path}");
                }
                Err(error) => { eprintln!("ANLZ pointer rescan failed: {}", error.detail.unwrap_or_default()); std::process::exit(1); }
            }
            true
        }
        Some("--validate-anlz-path-four-decks") => {
            use std::io::{BufRead,BufReader,Cursor};
            let Some(input_path)=args.get(2) else{eprintln!("Usage: ... <pointer-file>");std::process::exit(2)};
            match MacMemory::new(){Ok(memory)=>{
                let content=std::fs::read_to_string(input_path).unwrap_or_else(|e|{eprintln!("{e}");std::process::exit(1)});
                if content.lines().any(|line|line=="METHOD\tanlz-reference-shape-search"){
                    let mut roots=Vec::new();let mut deck_offsets=Vec::new();let mut addresses=Vec::new();let mut paths=Vec::new();let mut valid=true;
                    for line in content.lines().filter(|line|line.starts_with("PATH\t")).take(4){let fields:Vec<&str>=line.split('\t').collect();if fields.len()!=3{valid=false;break}let Some(root)=fields[1].strip_prefix("root+0x").and_then(|v|usize::from_str_radix(v,16).ok())else{valid=false;break};let offsets:Vec<usize>=fields[2].split_whitespace().filter_map(|v|usize::from_str_radix(v,16).ok()).collect();if offsets.is_empty(){valid=false;break}let Some(mut address)=memory.read_bytes(memory.base_address+root,8).ok().and_then(|b|<[u8;8]>::try_from(b).ok()).map(usize::from_ne_bytes)else{valid=false;break};for offset in &offsets[..offsets.len()-1]{let Some(next)=memory.read_bytes(address+*offset,8).ok().and_then(|b|<[u8;8]>::try_from(b).ok()).map(usize::from_ne_bytes)else{valid=false;break};address=next}if !valid{break}let final_address=address+offsets[offsets.len()-1];let Some(value)=memory.read_c_string(final_address,1024)else{valid=false;break};let parsed=value.ends_with(".DAT")&&std::fs::read(&value).ok().is_some_and(|b|rekordcrate::anlz::ANLZ::read(&mut Cursor::new(b)).is_ok());if !parsed{valid=false;break}roots.push(fields[1].to_string());deck_offsets.push(fields[2].to_string());addresses.push(final_address);paths.push(value);}
                    valid=valid&&roots.len()==4&&roots.iter().collect::<std::collections::HashSet<_>>().len()==1&&addresses.iter().collect::<std::collections::HashSet<_>>().len()==4&&paths.iter().collect::<std::collections::HashSet<_>>().len()==4;
                    if valid{println!("RKBX_ANLZ_COMMON\troot={}\tdeck_offsets={}\taddresses={}\tvalues={}",roots[0],deck_offsets.join("|"),addresses.iter().map(|a|format!("0x{a:X}")).collect::<Vec<_>>().join(","),paths.iter().map(|p|p.replace('\t'," ")).collect::<Vec<_>>().join("|"));println!("RKBX_ANLZ_COMMON_COMPLETE\tmatches=1");std::process::exit(0)}
                    println!("RKBX_ANLZ_COMMON_COMPLETE\tmatches=0");std::process::exit(1)
                }
                let input=BufReader::new(std::fs::File::open(input_path).unwrap_or_else(|e|{eprintln!("{e}");std::process::exit(1)}));
                let mut matches:Vec<(usize,usize,String,String,usize,Vec<usize>,Vec<String>)>=Vec::new();
                for line in input.lines().map_while(Result::ok){let fields:Vec<&str>=line.split('\t').collect();if fields.len()!=3||fields[0]!="PATH"{continue}
                    let Some(root)=fields[1].strip_prefix("root+0x").and_then(|v|usize::from_str_radix(v,16).ok())else{continue};let offsets:Vec<usize>=fields[2].split_whitespace().filter_map(|v|usize::from_str_radix(v,16).ok()).collect();if offsets.len()<2{continue}
                    for selector_index in 0..offsets.len()-1{let mut addresses=Vec::new();let mut paths=Vec::new();let mut valid=true;
                        for selector in [0usize,8,0x10,0x18]{let mut path=offsets.clone();path[selector_index]=selector;let Some(mut address)=memory.read_bytes(memory.base_address+root,8).ok().and_then(|b|<[u8;8]>::try_from(b).ok()).map(usize::from_ne_bytes)else{valid=false;break};
                            for offset in &path[..path.len()-1]{let Some(next)=memory.read_bytes(address+*offset,8).ok().and_then(|b|<[u8;8]>::try_from(b).ok()).map(usize::from_ne_bytes)else{valid=false;break};address=next}if !valid{break}let final_address=address+path[path.len()-1];let Some(value)=memory.read_c_string(final_address,1024)else{valid=false;break};
                            let parsed=value.ends_with(".DAT")&&std::fs::read(&value).ok().is_some_and(|b|rekordcrate::anlz::ANLZ::read(&mut Cursor::new(b)).is_ok());if !parsed{valid=false;break}addresses.push(final_address);paths.push(value);
                        }if valid&&addresses.iter().collect::<std::collections::HashSet<_>>().len()==4{matches.push((offsets.len(),offsets.iter().sum(),fields[1].into(),fields[2].into(),selector_index,addresses,paths))}
                    }
                }matches.sort_by_key(|v|(v.0,v.1));if let Some((_,_,root,offsets,index,addresses,paths))=matches.first(){println!("RKBX_ANLZ_COMMON\troot={root}\toffsets={offsets}\tselector_index={index}\taddresses={}\tvalues={}",addresses.iter().map(|a|format!("0x{a:X}")).collect::<Vec<_>>().join(","),paths.iter().map(|p|p.replace('\t'," ")).collect::<Vec<_>>().join("|"))}println!("RKBX_ANLZ_COMMON_COMPLETE\tmatches={}",matches.len());if matches.is_empty(){std::process::exit(1)}
            }Err(error)=>{eprintln!("ANLZ four-deck validation failed: {}",error.detail.unwrap_or_default());std::process::exit(1)}}true
        }
        Some("--read-best-pointer-path") => {
            use std::io::{BufRead, BufReader};
            let Some(input_path) = args.get(2).map(std::path::PathBuf::from) else {
                eprintln!("Usage: rkbx_link --read-best-pointer-path <pointer-file>");
                std::process::exit(2);
            };
            match MacMemory::new() {
                Ok(memory) => {
                    let input = BufReader::new(std::fs::File::open(&input_path).unwrap_or_else(|error| {
                        eprintln!("Unable to open {}: {error}", input_path.display());
                        std::process::exit(1);
                    }));
                    let mut best: Option<(usize, usize, usize, Vec<usize>, String)> = None;
                    for line in input.lines().map_while(Result::ok) {
                        let fields: Vec<&str> = line.split('\t').collect();
                        if fields.len() != 3 || fields[0] != "PATH" { continue; }
                        let Some(root) = fields[1].strip_prefix("root+0x")
                            .and_then(|value| usize::from_str_radix(value, 16).ok()) else { continue };
                        let offsets: Vec<usize> = fields[2].split_whitespace()
                            .filter_map(|value| usize::from_str_radix(value, 16).ok()).collect();
                        if offsets.is_empty() { continue; }
                        let score = (offsets.len(), offsets.iter().sum::<usize>());
                        if best.as_ref().is_none_or(|item| score < (item.0, item.1)) {
                            best = Some((score.0, score.1, root, offsets, line));
                        }
                    }
                    let Some((_, _, root, offsets, line)) = best else {
                        eprintln!("The pointer file contains no paths");
                        std::process::exit(1);
                    };
                    let bytes = memory.read_bytes(memory.base_address + root, 8).unwrap_or_else(|_| {
                        eprintln!("The preferred path root is unreadable");
                        std::process::exit(1);
                    });
                    let mut address = usize::from_ne_bytes(bytes.as_slice().try_into().unwrap());
                    for offset in &offsets[..offsets.len() - 1] {
                        let bytes = memory.read_bytes(address.saturating_add(*offset), 8).unwrap_or_else(|_| {
                            eprintln!("The preferred path broke before its final value");
                            std::process::exit(1);
                        });
                        address = usize::from_ne_bytes(bytes.as_slice().try_into().unwrap());
                    }
                    let final_address = address.saturating_add(offsets[offsets.len() - 1]);
                    let bytes = memory.read_bytes(final_address, 4).unwrap_or_else(|_| {
                        eprintln!("The preferred path final value is unreadable");
                        std::process::exit(1);
                    });
                    let value = f32::from_ne_bytes(bytes.as_slice().try_into().unwrap());
                    println!("RKBX_LIVE_POINTER\t{}\t0x{final_address:X}\t{value}", line.strip_prefix("PATH\t").unwrap_or(&line));
                }
                Err(error) => {
                    eprintln!("Live pointer read failed: {}", error.detail.unwrap_or_default());
                    std::process::exit(1);
                }
            }
            true
        }
        Some("--monitor-best-pointer-path") => {
            use std::io::{BufRead, BufReader, Write};
            let Some(input_path) = args.get(2).map(std::path::PathBuf::from) else {
                eprintln!("Usage: rkbx_link --monitor-best-pointer-path <pointer-file> [interval-ms]");
                std::process::exit(2);
            };
            let interval = args.get(3).and_then(|value| value.parse::<u64>().ok())
                .unwrap_or(200).clamp(50, 5_000);
            let configured_offsets = args.get(4).zip(args.get(5)).and_then(|(offsets_path, version)| {
                let logger = Rc::new(Logger::new(false));
                RekordboxOffsets::from_file(offsets_path, ScopedLogger::new(&logger, "Pointer reference"))
                    .ok()?.remove(version)
            });
            match MacMemory::new() {
                Ok(memory) => {
                    let input = BufReader::new(std::fs::File::open(&input_path).unwrap_or_else(|error| {
                        eprintln!("Unable to open {}: {error}", input_path.display());
                        std::process::exit(1);
                    }));
                    let mut best: Option<(usize, usize, usize, Vec<usize>, String)> = None;
                    for line in input.lines().map_while(Result::ok) {
                        let fields: Vec<&str> = line.split('\t').collect();
                        if fields.len() != 3 || fields[0] != "PATH" { continue; }
                        let Some(root) = fields[1].strip_prefix("root+0x")
                            .and_then(|value| usize::from_str_radix(value, 16).ok()) else { continue };
                        let offsets: Vec<usize> = fields[2].split_whitespace()
                            .filter_map(|value| usize::from_str_radix(value, 16).ok()).collect();
                        if offsets.is_empty() { continue; }
                        let score = (offsets.len(), offsets.iter().sum::<usize>());
                        if best.as_ref().is_none_or(|item| score < (item.0, item.1)) {
                            best = Some((score.0, score.1, root, offsets, line));
                        }
                    }
                    let Some((_, _, root, offsets, line)) = best else {
                        eprintln!("The pointer file contains no paths");
                        std::process::exit(1);
                    };
                    let path = line.strip_prefix("PATH\t").unwrap_or(&line);
                    let mut stdout = std::io::stdout().lock();
                    loop {
                        let result = (|| -> Option<(usize, f32)> {
                            let bytes = memory.read_bytes(memory.base_address + root, 8).ok()?;
                            let mut address = usize::from_ne_bytes(bytes.as_slice().try_into().ok()?);
                            for offset in &offsets[..offsets.len() - 1] {
                                let bytes = memory.read_bytes(address.saturating_add(*offset), 8).ok()?;
                                address = usize::from_ne_bytes(bytes.as_slice().try_into().ok()?);
                            }
                            let final_address = address.saturating_add(offsets[offsets.len() - 1]);
                            let bytes = memory.read_bytes(final_address, 4).ok()?;
                            Some((final_address, f32::from_ne_bytes(bytes.as_slice().try_into().ok()?)))
                        })();
                        match result {
                            Some((address, value)) => {
                                let reference = configured_offsets.as_ref().and_then(|offsets| {
                                    let resolve = |pointer: &memory::Pointer| -> Option<usize> {
                                        let mut address = memory.base_address;
                                        for offset in &pointer.offsets {
                                            let bytes = memory.read_bytes(address.saturating_add(*offset), 8).ok()?;
                                            address = usize::from_ne_bytes(bytes.as_slice().try_into().ok()?);
                                        }
                                        Some(address.saturating_add(pointer.final_offset))
                                    };
                                    let master_address = resolve(&offsets.masterdeck_index)?;
                                    let master_index = *memory.read_bytes(master_address, 1).ok()?.first()? as usize;
                                    let bpm_pointer = offsets.current_bpm.get(master_index)?;
                                    let bpm_address = resolve(bpm_pointer)?;
                                    let bytes = memory.read_bytes(bpm_address, 4).ok()?;
                                    let bpm = f32::from_ne_bytes(bytes.as_slice().try_into().ok()?);
                                    Some((master_index, bpm_address, bpm))
                                });
                                if let Some((master_index, reference_address, reference_value)) = reference {
                                    let matches = value.is_finite() && reference_value.is_finite()
                                        && (value - reference_value).abs() <= 0.01;
                                    writeln!(stdout, "RKBX_LIVE_POINTER\t{path}\t0x{address:X}\t{value}\tref_deck={}\tref_address=0x{reference_address:X}\tref_value={reference_value}\tref_match={matches}", master_index + 1).ok();
                                } else {
                                    writeln!(stdout, "RKBX_LIVE_POINTER\t{path}\t0x{address:X}\t{value}").ok();
                                }
                                stdout.flush().ok();
                            }
                            None => {
                                writeln!(stdout, "RKBX_LIVE_POINTER_ERROR\t{path}").ok();
                                stdout.flush().ok();
                                std::process::exit(1);
                            }
                        }
                        std::thread::sleep(std::time::Duration::from_millis(interval));
                    }
                }
                Err(error) => {
                    eprintln!("Live pointer monitor failed: {}", error.detail.unwrap_or_default());
                    std::process::exit(1);
                }
            }
        }
        Some("--pointer-scan") => {
            use std::collections::{HashMap, HashSet};
            let Some(target) = args.get(2)
                .and_then(|value| usize::from_str_radix(value.trim_start_matches("0x"), 16).ok())
            else {
                eprintln!("Usage: rkbx_link --pointer-scan <hex-address> [max-offset] [max-depth]");
                std::process::exit(2);
            };
            let max_offset = args.get(3).and_then(|value| usize::from_str_radix(value.trim_start_matches("0x"), 16).ok()).unwrap_or(0x1000);
            let max_depth = args.get(4).and_then(|value| value.parse::<usize>().ok()).unwrap_or(5).clamp(1, 8);
            match MacMemory::new() {
                Ok(memory) => {
                    let mut frontier = vec![(target, Vec::<usize>::new())];
                    let mut visited = HashSet::new();
                    let mut path_count = 0usize;
                    for depth in 1..=max_depth {
                        let targets: Vec<usize> = frontier.iter().map(|(address, _)| *address).collect();
                        let mut refs = memory.scan_pointer_ranges(&targets, max_offset, 20_000).unwrap_or_default();
                        refs.sort_unstable_by_key(|reference| reference.offset);
                        println!("RKBX_POINTER_STAGE\tdepth={depth}\ttargets={}\treferences={}", targets.len(), refs.len());
                        let paths_by_target: HashMap<usize, Vec<Vec<usize>>> = frontier.iter().fold(HashMap::new(), |mut map, (address, path)| {
                            map.entry(*address).or_insert_with(Vec::new).push(path.clone());
                            map
                        });
                        let mut next = Vec::new();
                        for reference in refs {
                            let Some(paths) = paths_by_target.get(&reference.target) else { continue };
                            for path in paths {
                                let mut offsets = Vec::with_capacity(path.len() + 1);
                                offsets.push(reference.offset);
                                offsets.extend_from_slice(path);
                                if reference.location >= memory.base_address {
                                    let root = reference.location - memory.base_address;
                                    if root <= 0x1000_0000 && path_count < 500 {
                                        let chain = offsets.iter().map(|offset| format!("{offset:X}")).collect::<Vec<_>>().join(" ");
                                        println!("RKBX_POINTER_PATH\troot+0x{root:X}\t{chain}");
                                        path_count += 1;
                                        continue;
                                    }
                                }
                                if visited.insert(reference.location) && next.len() < 2_000 {
                                    next.push((reference.location, offsets));
                                }
                            }
                        }
                        frontier = next;
                        if frontier.is_empty() || path_count >= 500 { break; }
                    }
                    println!("RKBX_POINTER_COMPLETE\tpaths={path_count}\tlimit_reached={}", path_count >= 500);
                }
                Err(error) => {
                    eprintln!("Pointer scan failed: {}", error.detail.unwrap_or_default());
                    std::process::exit(1);
                }
            }
            true
        }
        Some("--validate-pointer-paths") => {
            let Some(target) = args.get(2).and_then(|value| value.parse::<f32>().ok()) else {
                eprintln!("Usage: rkbx_link --validate-pointer-paths <bpm> <tolerance> <path>...");
                std::process::exit(2);
            };
            let tolerance = args.get(3).and_then(|value| value.parse::<f32>().ok()).unwrap_or(0.01).abs();
            match MacMemory::new() {
                Ok(memory) => {
                    let mut valid = 0usize;
                    for encoded in args.iter().skip(4) {
                        let fields: Vec<&str> = encoded.split('\t').collect();
                        if fields.len() < 3 { continue; }
                        let Some(root) = fields[1].strip_prefix("root+0x")
                            .and_then(|value| usize::from_str_radix(value, 16).ok()) else { continue };
                        let offsets: Vec<usize> = fields[2].split_whitespace()
                            .filter_map(|value| usize::from_str_radix(value, 16).ok()).collect();
                        if offsets.is_empty() { continue; }
                        let Ok(root_bytes) = memory.read_bytes(memory.base_address + root, 8) else { continue };
                        let Ok(root_raw) = <[u8; 8]>::try_from(root_bytes.as_slice()) else { continue };
                        let mut address = usize::from_ne_bytes(root_raw);
                        let mut failed = false;
                        for offset in &offsets[..offsets.len() - 1] {
                            let Ok(bytes) = memory.read_bytes(address + offset, 8) else { failed = true; break };
                            let Ok(raw) = <[u8; 8]>::try_from(bytes.as_slice()) else { failed = true; break };
                            address = usize::from_ne_bytes(raw);
                        }
                        if failed { continue; }
                        let final_address = address + offsets[offsets.len() - 1];
                        let Ok(bytes) = memory.read_bytes(final_address, 4) else { continue };
                        let Ok(raw) = <[u8; 4]>::try_from(bytes.as_slice()) else { continue };
                        let value = f32::from_ne_bytes(raw);
                        if value.is_finite() && (value - target).abs() <= tolerance {
                            println!("RKBX_VALID_PATH\t{}\t{}\t0x{final_address:X}\t{value}", fields[1], fields[2]);
                            valid += 1;
                        }
                    }
                    println!("RKBX_VALIDATION_COMPLETE\tvalid={valid}");
                }
                Err(error) => {
                    eprintln!("Pointer validation failed: {}", error.detail.unwrap_or_default());
                    std::process::exit(1);
                }
            }
            true
        }
        Some("--probe-memory-access") => {
            match MacMemory::new() {
                Ok(memory) => {
                    println!("RKBX_MEMORY_ACCESS\tready\tbase\t0x{:X}", memory.base_address);
                }
                Err(error) => {
                    eprintln!(
                        "RKBX_MEMORY_ACCESS\tunavailable\t{}",
                        error.detail.unwrap_or_else(|| "unknown error".to_string())
                    );
                    std::process::exit(1);
                }
            }
            true
        }
        _ => false,
    }
}

fn update_routine(license: &str, repo: &str, logger: ScopedLogger, update_offsets: bool, is_yes_to_all: bool) {
    // The native macOS bundle is self-contained and ships its validated offset
    // file. Respect app.auto_update before making any network request; the old
    // upstream order fetched the Windows version marker even when updates were
    // disabled.
    if !update_offsets {
        logger.info("Auto update disabled, skipping remote update checks");
        return;
    }

    logger.info("Checking for updates...");
    // Use the platform-specific release marker: version_macos for the native
    // macOS application and the historical version_exe marker elsewhere.
    let new_application_version = match get_git_file_http(APPLICATION_VERSION_FILE, repo) {
        Ok(version) => version,
        Err(e) => {
            logger.err(&format!(
                "Failed to fetch the {APPLICATION_VERSION_FILE} application version from repository: {e}"
            ));
            return;
        }
    };
    let new_application_version = new_application_version.trim();

    if new_application_version == VERSION {
        logger.info(&format!("Program up to date (v{new_application_version})"));
    } else {
        logger.warn(" ");
        logger.warn(&format!(
            "   !! An application update is available: v{new_application_version} !!"
        ));
        logger.warn("Update the program to get the latest offset updates");
        logger.warn("https://github.com/DavidROnyx/rkbx-link-ui/releases/latest");
        logger.warn("");
        return;
    }

    #[cfg(target_os = "macos")]
    {
        // macOS offsets are community-maintained in this repository. Never
        // write the licensed Windows offset payload into offsets-macos.
        let _ = license;
        let remote_offsets = match get_git_file_http("data/offsets-macos", repo) {
            Ok(offsets) => offsets,
            Err(e) => {
                logger.err(&format!("Failed to fetch macOS offsets from repository: {e}"));
                return;
            }
        };

        if fs::read_to_string(OFFSETS_PATH).ok().as_deref() == Some(remote_offsets.as_str()) {
            logger.info("macOS offsets are up to date");
            return;
        }

        logger.info("A macOS offset update is available");
        if y_n("Update macOS offsets?", is_yes_to_all) {
            match fs::write(OFFSETS_PATH, remote_offsets) {
                Ok(()) => logger.good("macOS offsets updated"),
                Err(e) => logger.err(&format!("Failed to write macOS offsets: {e}")),
            }
        }
        return;
    }

    #[cfg(not(target_os = "macos"))]
    {
        // The original licensed update flow remains available for Windows.
        let Ok(new_offset_version) = get_licensed_file("version_offsets", license, &logger) else {
            logger.err("Failed to fetch new offset version");
            return;
        };
        let Ok(new_offset_version) = new_offset_version.trim().parse::<i32>() else {
            logger.err(&format!(
                "Failed to parse new offset version: {new_offset_version}"
            ));
            return;
        };

        let mut update_offsets = false;

        if Path::new(OFFSETS_PATH).exists() {
            if Path::new("./data/version_offsets").exists() {
                match fs::read_to_string("./data/version_offsets") {
                    Ok(version_offsets) => {
                        if let Ok(version) = version_offsets.trim().parse::<i32>() {
                            if version < new_offset_version {
                                logger.info("Offset update available");
                                update_offsets = true;
                            } else {
                                logger.info(&format!("Offsets up to date (v{new_offset_version})"));
                            }
                        } else {
                            logger.err("Failed to parse version_offsets file");
                            update_offsets = true;
                        }
                    }
                    Err(e) => {
                        logger.err(&format!("Failed to read version_offsets file: {e}"));
                        update_offsets = true;
                    }
                }
            } else {
                logger.warn("Missing version_offsets file");
                update_offsets = true;
            }
        } else {
            logger.warn("Missing offsets file");
            update_offsets = true;
        }

        if update_offsets && y_n("Update offsets?", is_yes_to_all) {
            logger.info("Downloading offsets...");
            match get_licensed_file("offsets", license, &logger) {
                Ok(offsets) => {
                    std::fs::write(OFFSETS_PATH, offsets).expect("Failed to write offsets file!");
                    std::fs::write("./data/version_offsets", new_offset_version.to_string()).expect("Failed to write version_offsets file!");
                    logger.good("Offsets updated");
                }
                Err(e) => {
                    logger.err(&format!("Failed to fetch offsets from server: {e}"));
                }
            }
        }
    }
}

fn get_git_file_http(path: &str, repo: &str) -> Result<String, String> {
    let url = format!("https://raw.githubusercontent.com/{repo}/{path}");
    let Ok(res) = reqwest::blocking::get(&url) else {
        return Err(format!("Get error: {}", &url));
    };
    if res.status().is_success() {
        Ok(res.text().map_err(|e| e.to_string())?)
    } else {
        Err(format!("Get error {}: {}", res.status(), &url))
    }
}

#[cfg(not(target_os = "macos"))]
fn get_licensed_file(path: &str, license: &str, logger: &ScopedLogger) -> Result<String, String> {
    let url = format!("https://{LICENSE_SERVER}/{path}?license={license}");
    logger.debug(&format!("Fetching: {}", &url));
    let client = reqwest::blocking::Client::builder()
        .danger_accept_invalid_certs(cfg!(feature = "dev"))
        .build()
        .unwrap();

    let res = match client.get(&url).send() {
        Ok(res) => res,
        Err(e) => return Err(format!("Get error: {e}")),
    };

    logger.debug(&format!("{}: {}", res.status(), &url));

    match res.status() {
        reqwest::StatusCode::UNAUTHORIZED => {
            logger.warn("Evaluation or invalid license. Check your license key and try again.");
            Err("Unauthorized".to_string())
        }
        reqwest::StatusCode::OK => Ok(res.text().map_err(|e| e.to_string())?),
        _ => Err(format!("Get error {}: {}", res.status(), &url)),
    }
}

fn y_n(msg: &str, is_yes_to_all: bool) -> bool {
    if is_yes_to_all {
        return true;
    }

    use std::io::{self, Write};
    let mut input = String::new();
    print!("{msg} (y/n): ");
    io::stdout().flush().unwrap();
    io::stdin().read_line(&mut input).unwrap();
    matches!(input.trim().to_lowercase().as_str(), "y" | "yes")
}

fn enter_to_exit() {
    use std::io::{self, Write};
    let mut input = String::new();
    print!("Press Enter to exit...");
    io::stdout().flush().unwrap();
    io::stdin().read_line(&mut input).unwrap();
}

// !cargo r
