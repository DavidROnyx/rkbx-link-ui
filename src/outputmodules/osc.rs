use rosc::{encoder::encode, OscMessage, OscPacket};
use std::cell::RefCell;
use std::collections::HashMap;
use std::net::{SocketAddr, ToSocketAddrs, UdpSocket};
use std::time::{Duration, Instant};

use crate::{beatkeeper::TrackInfo, config::Config, log::ScopedLogger, utils::PhraseParser};

use super::{ModuleCreateOutput, OutputModule};

enum OutputFormat{
    String,
    Int,
    Float
}

impl OutputFormat {
    fn from_str(s: &str) -> Option<Self> {
        match s {
            "string" => Some(OutputFormat::String),
            "int" => Some(OutputFormat::Int),
            "float" => Some(OutputFormat::Float),
            _ => None,
        }
    }
}

struct MessageToggles{
    /*beat: bool,
    beat_master: bool,*/


    beat_subdivs: Vec<f32>,
    beat_master_subdivs: Vec<f32>,
    beat_triggers: Vec<f32>,
    beat_master_triggers: Vec<f32>,

    beat_trigger_autorelease: bool,
    time: bool,
    time_master: bool,
    phrase: bool,
    phrase_master: bool,
    phrase_output_format: OutputFormat,
}


impl MessageToggles{
    fn new(conf: &Config, logger: ScopedLogger) -> Self{
        let mut subdivs = ["msg.n/beat/subdiv", "msg.n/beat/trigger", "msg.master/beat/subdiv", "msg.master/beat/trigger"].iter().map(|conf_key|{
            conf.get_or_default(conf_key, String::new()).split(",").filter_map(|x|{
                if x.is_empty(){
                    return None;
                }
                if let Ok(val) = x.trim().parse::<f32>(){
                    Some(val)
                }else{
                    logger.err(&format!("Error parsing value '{x}' in key {conf_key}"));
                    None
                }
            }).collect()
        });

        MessageToggles { 
            /*beat: conf.get_or_default("msg.n/beat", false),
            beat_master: conf.get_or_default("msg.master/beat", false),*/


            beat_subdivs: subdivs.next().unwrap(),
            beat_triggers: subdivs.next().unwrap(),
            beat_master_subdivs: subdivs.next().unwrap(),
            beat_master_triggers: subdivs.next().unwrap(),

            beat_trigger_autorelease: conf.get_or_default("trigger_autorelease", false),
            time: conf.get_or_default("msg.n/time", false), 
            time_master: conf.get_or_default("msg.master/time", true), 
            phrase: conf.get_or_default("msg.n/phrase", false), 
            phrase_master:  conf.get_or_default("msg.master/phrase", true),
            phrase_output_format: {
                let fmt = conf.get_or_default("phrase_output_format", "string".to_string());
                match OutputFormat::from_str(&fmt) {
                    Some(format) => format,
                    None => {
                        logger.err(&format!("Unknown phrase output format: {fmt}"));
                        OutputFormat::String
                    }
                }
            }
        }
    } 
}

#[derive(Default)]
struct MasterState {
    bpm: Option<f32>,
    original_bpm: Option<f32>,
    beat: Option<f32>,
    time: Option<f32>,
    track: Option<TrackInfo>,
    phrase: Option<String>,
    next_phrase: Option<String>,
    next_phrase_in: Option<i32>,
}

pub struct Osc {
    socket: UdpSocket,
    destinations: Vec<SocketAddr>,
    info_sent: bool,
    logger: ScopedLogger,
    message_toggles: MessageToggles,
    send_period: i32,
    send_period_counter: i32,
    last_beat_master: f32,
    last_beats: Vec<f32>,
    resend_master_every: Duration,
    last_master_resend: Instant,
    master_state: MasterState,
    /// Emit machine-readable OSC events for the native macOS front-end.
    /// Kept behind an environment variable so the CLI remains unchanged.
    gui_events: bool,
    /// Last time a continuously changing value was exposed to SwiftUI.
    /// This does not throttle the UDP stream itself.
    gui_last_continuous_event: RefCell<HashMap<String, Instant>>,
    /// Avoid flooding stdout and SwiftUI when a destination is temporarily
    /// unreachable. UDP sends are still attempted for every packet.
    send_error_last_reported: RefCell<HashMap<SocketAddr, Instant>>,
}




impl Osc {
    fn send_float(&self, addr: &str, value: f32) {
        let msg = OscPacket::Message(OscMessage {
            addr: addr.to_string(),
            args: vec![rosc::OscType::Float(value)],
        });
        self.send(msg);
    }

    fn send_string(&self, addr: &str, value: &str) {
        let msg = OscPacket::Message(OscMessage {
            addr: addr.to_string(),
            args: vec![rosc::OscType::String(value.to_string())],
        });
        self.send(msg);
    }

    fn send_int(&self, addr: &str, value: i32) {
        let msg = OscPacket::Message(OscMessage {
            addr: addr.to_string(),
            args: vec![rosc::OscType::Int(value)],
        });
        self.send(msg);
    }

    fn send(&self, msg: OscPacket) {
        let packet = match encode(&msg){
            Ok(packet) => packet,
            Err(e) => {
                self.logger.err(&format!("Failed to encode OSC message: {e}"));
                return;
            }
        };
        for destination in &self.destinations {
            if let Err(e) = self.socket.send_to(&packet, destination) {
                let now = Instant::now();
                let mut last_reports = self.send_error_last_reported.borrow_mut();
                let should_report = last_reports
                    .get(destination)
                    .is_none_or(|last| now.duration_since(*last) >= Duration::from_secs(2));
                if should_report {
                    last_reports.insert(*destination, now);
                    self.logger.err(&format!(
                        "Failed to send OSC message to {destination}: {e} (further errors are rate-limited)"
                    ));
                }
            }
        }

        if self.gui_events {
            if let OscPacket::Message(message) = &msg {
                let continuous = message.addr.ends_with("/time")
                    || message.addr.contains("/beat/subdiv/");
                if continuous {
                    let now = Instant::now();
                    let mut last_events = self.gui_last_continuous_event.borrow_mut();
                    if last_events
                        .get(&message.addr)
                        .is_some_and(|last| now.duration_since(*last) < Duration::from_millis(100))
                    {
                        return;
                    }
                    last_events.insert(message.addr.clone(), now);
                }
                let (value_type, value) = match message.args.first() {
                    Some(rosc::OscType::Float(value)) => ("float", value.to_string()),
                    Some(rosc::OscType::Int(value)) => ("int", value.to_string()),
                    Some(rosc::OscType::String(value)) => ("string", value.clone()),
                    Some(value) => ("other", format!("{value:?}")),
                    None => ("none", String::new()),
                };
                let value = value.replace(['\t', '\n', '\r'], " ");
                let destinations = self
                    .destinations
                    .iter()
                    .map(ToString::to_string)
                    .collect::<Vec<_>>()
                    .join(", ");
                println!(
                    "[RKBX_OSC]\t{}\t{}\t{}\t{}",
                    message.addr, value_type, value, destinations
                );
            }
        }
    }
}

impl Osc {
    pub fn create(conf: Config, logger: ScopedLogger) -> ModuleCreateOutput {
        let destination_config =
            conf.get_or_default("destination", "127.0.0.1:9999".to_string());
        let mut destinations = Vec::new();
        for destination in destination_config.split(',').map(str::trim) {
            match destination.to_socket_addrs() {
                Ok(addresses) => destinations.extend(addresses),
                Err(e) => {
                    logger.err(&format!(
                        "Failed to resolve OSC destination '{destination}': {e}"
                    ));
                    return Err(());
                }
            }
        }
        if destinations.is_empty() {
            logger.err("No valid OSC destinations configured");
            return Err(());
        }

        let socket =
            match UdpSocket::bind(conf.get_or_default("source", "127.0.0.1:8888".to_string())) {
                Ok(socket) => socket,
                Err(e) => {
                    logger.err(&format!("Failed to open source socket: {e}"));
                    return Err(());
                }
            };

        Ok(Box::new(Osc {
            socket,
            destinations,
            info_sent: false,
            logger: logger.clone(),
            message_toggles: MessageToggles::new(&conf, logger),
            send_period: conf.get_or_default("send_every_nth", 2),
            send_period_counter: 0,
            last_beat_master: 0.0,
            last_beats: vec![0.0; 4],
            resend_master_every: Duration::from_secs(conf.get_or_default("resend_master_every", 0)),
            last_master_resend: Instant::now(),
            master_state: MasterState::default(),
            gui_events: std::env::var_os("RKBX_GUI_EVENTS").is_some(),
            gui_last_continuous_event: RefCell::new(HashMap::new()),
            send_error_last_reported: RefCell::new(HashMap::new()),
        }))
    }
}

// TODO: Avoid formatting strings every loop
impl OutputModule for Osc {
    fn pre_update(&mut self) {
        self.send_period_counter = (self.send_period_counter + 1) % self.send_period;
    }

    fn bpm_changed_master(&mut self, bpm: f32) {
        self.master_state.bpm = Some(bpm);
        self.send_float("/master/bpm/current", bpm);
    }

    fn bpm_changed(&mut self, bpm: f32, deck: usize) {
        self.send_float(&format!("/{deck}/bpm/current"), bpm);
    }

    fn original_bpm_changed_master(&mut self, bpm: f32) {
        self.master_state.original_bpm = Some(bpm);
        self.send_float("/master/bpm/original", bpm);
    }

    fn original_bpm_changed(&mut self, bpm: f32, deck: usize) {
        self.send_float(&format!("/{deck}/bpm/original"), bpm);
    }

    fn beat_update_master(&mut self, beat: f32) {
        self.master_state.beat = Some(beat);
        if self.send_period_counter != 0 {
            return;
        }

        for d in &self.message_toggles.beat_master_subdivs{
            let value = (beat % d) / d;
            self.send_float(&format!("/master/beat/subdiv/{d}"), value);
        }

        for d in &self.message_toggles.beat_master_triggers{
            if beat % d < self.last_beat_master % d {
                self.send_float(&format!("/master/beat/trigger/{d}"), 1.);
            }else if self.message_toggles.beat_trigger_autorelease && (beat + d * 0.2) % d < (self.last_beat_master + d * 0.2) % d{
                self.send_float(&format!("/master/beat/trigger/{d}"), 0.);
            }
        }
        
        self.last_beat_master = beat;
    }


    fn time_update_master(&mut self, time: f32) {
        self.master_state.time = Some(time);
        if self.send_period_counter != 0 {
            return;
        }
        if self.message_toggles.time_master{
            self.send_float("/master/time", time);
        }
    }

    fn beat_update(&mut self, beat: f32, deck: usize) {
        if self.send_period_counter != 0 {
            return;
        }

        for d in &self.message_toggles.beat_subdivs{
            let value = (beat % d) / d;
            self.send_float(&format!("/{deck}/beat/subdiv/{d}"), value);
        }


        for d in &self.message_toggles.beat_triggers{
            if beat % d < self.last_beats[deck] % d {
                self.send_float(&format!("/{deck}/beat/trigger/{d}"), 1.);
            }else if self.message_toggles.beat_trigger_autorelease && (beat + d * 0.2) % d < (self.last_beats[deck] + d * 0.2) % d{
                self.send_float(&format!("/{deck}/beat/trigger/{d}"), 0.);
            }
        }
        self.last_beats[deck] = beat;
    }

    fn time_update(&mut self, time: f32, deck: usize) {
        if self.send_period_counter != 0 {
            return;
        }
        if self.message_toggles.time{
            self.send_float(&format!("/{deck}/time"), time);
        }
    }

    fn track_changed(&mut self, track: &TrackInfo, deck: usize) {
        self.send_string(&format!("/{deck}/track/title"), &track.title);
        self.send_string(&format!("/{deck}/track/artist"), &track.artist);
        self.send_string(&format!("/{deck}/track/album"), &track.album);
    }

    fn track_changed_master(&mut self, track: &TrackInfo) {
        self.master_state.track = Some(track.clone());
        self.send_string("/master/track/title", &track.title);
        self.send_string("/master/track/artist", &track.artist);
        self.send_string("/master/track/album", &track.album);
    }

    fn slow_update(&mut self) {
        if !self.info_sent {
            self.info_sent = true;

            let source_addr = if let Ok(addr) = self.socket.local_addr() {
                addr.to_string()
            } else {
                "No source!!".to_string()
            };
            let targets = self
                .destinations
                .iter()
                .map(ToString::to_string)
                .collect::<Vec<_>>()
                .join(", ");
            self.logger.info(&format!("Sending {source_addr} -> {targets}"));
        }

        if self.resend_master_every.is_zero()
            || self.last_master_resend.elapsed() < self.resend_master_every
        {
            return;
        }
        self.last_master_resend = Instant::now();

        if let Some(bpm) = self.master_state.bpm {
            self.send_float("/master/bpm/current", bpm);
        }
        if let Some(bpm) = self.master_state.original_bpm {
            self.send_float("/master/bpm/original", bpm);
        }
        if let Some(beat) = self.master_state.beat {
            for subdivision in &self.message_toggles.beat_master_subdivs {
                self.send_float(
                    &format!("/master/beat/subdiv/{subdivision}"),
                    (beat % subdivision) / subdivision,
                );
            }
        }
        if self.message_toggles.time_master {
            if let Some(time) = self.master_state.time {
                self.send_float("/master/time", time);
            }
        }
        if let Some(track) = &self.master_state.track {
            self.send_string("/master/track/title", &track.title);
            self.send_string("/master/track/artist", &track.artist);
            self.send_string("/master/track/album", &track.album);
        }
        if self.message_toggles.phrase_master {
            if let Some(phrase) = &self.master_state.phrase {
                self.output_phrase("/master/phrase/current", phrase);
            }
            if let Some(phrase) = &self.master_state.next_phrase {
                self.output_phrase("/master/phrase/next", phrase);
            }
            if let Some(beats) = self.master_state.next_phrase_in {
                self.send_float("/master/phrase/countin", beats as f32);
            }
        }
    }

    fn phrase_changed_master(&mut self, phrase: &str) {
        self.master_state.phrase = Some(phrase.to_string());
        if self.message_toggles.phrase_master {
            self.output_phrase("/master/phrase/current", phrase);
        }
    }

    fn next_phrase_changed_master(&mut self, phrase: &str) {
        self.master_state.next_phrase = Some(phrase.to_string());
        if self.message_toggles.phrase_master {
            self.output_phrase("/master/phrase/next", phrase);
        }
    }

    fn next_phrase_in_master(&mut self, beats: i32) {
        self.master_state.next_phrase_in = Some(beats);
        if self.message_toggles.phrase_master {
            self.send_float("/master/phrase/countin", beats as f32);
        }
    }

    fn phrase_changed(&mut self, phrase: &str, deck: usize) {
        if self.message_toggles.phrase{
            self.output_phrase(&format!("/{deck}/phrase/current"), phrase);
        }
    }

    fn next_phrase_changed(&mut self, phrase: &str, deck: usize) {
        if self.message_toggles.phrase{
            self.output_phrase(&format!("/{deck}/phrase/next"), phrase);
        }
    }

    fn next_phrase_in(&mut self, beats: i32, deck: usize) {
        if self.message_toggles.phrase{
            self.send_float(&format!("/{deck}/phrase/countin"), beats as f32);
        }
    }
}

impl Osc{
    fn output_phrase(&self, addr: &str, phrase: &str){
        match self.message_toggles.phrase_output_format {
            OutputFormat::String => self.send_string(addr, phrase),
            OutputFormat::Int => self.send_int(addr, PhraseParser::phrase_name_to_index(phrase)),
            OutputFormat::Float => self.send_float(addr, PhraseParser::phrase_name_to_index(phrase) as f32),
        }
    }
}
