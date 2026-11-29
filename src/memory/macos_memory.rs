// macOS process memory reading using mach directly

use std::{collections::HashSet, mem};
use std::path::{Path, PathBuf};
use std::io::{BufRead, BufReader, BufWriter, Read, Write};
use std::process::Command;
use sysinfo::{ProcessesToUpdate, System};

use crate::memory::{MemBackend, MemoryReadError, MemoryReadErrorType};

// Mach kernel types
type MachPort = u32;
type KernReturn = i32;
type MachVmAddress = u64;
type MachVmSize = u64;
type VmRegionFlavor = i32;
type MachMsgTypeNumber = u32;

type Natural = u32;
const TASK_DYLD_INFO: u32 = 17;
const TASK_DYLD_INFO_COUNT: u32 =
    (mem::size_of::<TaskDyldInfo>() / mem::size_of::<Natural>()) as u32;
const VM_REGION_BASIC_INFO_64: VmRegionFlavor = 9;
const VM_PROT_READ: i32 = 0x01;
const KERN_INVALID_ADDRESS: KernReturn = 1;
const SCAN_CHUNK_SIZE: usize = 4 * 1024 * 1024;

fn io_memory_error(error: std::io::Error) -> MemoryReadError {
    MemoryReadError {
        pointer: None,
        address: 0,
        detail: Some(error.to_string()),
        error_type: MemoryReadErrorType::ReadMemoryFailed,
    }
}

#[repr(C)]
struct TaskDyldInfo {
    all_image_info_addr: u64,
    all_image_info_size: u64,
    all_image_info_format: i32,
}

// External mach functions
extern "C" {
    fn mach_task_self() -> MachPort;
    fn task_for_pid(target_tport: MachPort, pid: i32, t: *mut MachPort) -> KernReturn;
    fn task_info(
        target_task: MachPort,
        flavor: u32,
        task_info_out: *mut TaskDyldInfo,
        task_info_count: *mut u32,
    ) -> KernReturn;
    fn mach_vm_read_overwrite(
        target_task: MachPort,
        address: MachVmAddress,
        size: MachVmSize,
        data: MachVmAddress,
        out_size: *mut MachVmSize,
    ) -> KernReturn;
    fn mach_vm_region(
        target_task: MachPort,
        address: *mut MachVmAddress,
        size: *mut MachVmSize,
        flavor: VmRegionFlavor,
        info: *mut i32,
        info_count: *mut MachMsgTypeNumber,
        object_name: *mut MachPort,
    ) -> KernReturn;
    fn mach_port_deallocate(task: MachPort, name: MachPort) -> KernReturn;
}

// Re-export types for compatibility
pub type Pid = i32;

#[derive(Clone, Copy)]
pub struct ProcessHandle {
    task: MachPort,
}

#[derive(Debug, Clone, PartialEq)]
pub enum MemoryError {
    ProcessNotFound,
    TaskAccessDenied,
}

impl std::fmt::Display for MemoryError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            MemoryError::ProcessNotFound => write!(f, "Process not found"),
            MemoryError::TaskAccessDenied => {
                write!(f, "Task access denied (need sudo or entitlements)")
            }
        }
    }
}

impl From<MemoryError> for MemoryReadError {
    fn from(e: MemoryError) -> Self {
        let error_type = match e {
            MemoryError::ProcessNotFound => MemoryReadErrorType::ProcessNotFound,
            MemoryError::TaskAccessDenied => MemoryReadErrorType::ReadMemoryFailed,
        };
        MemoryReadError {
            pointer: None,
            address: 0,
            detail: Some(e.to_string()),
            error_type,
        }
    }
}

pub struct MacMemory {
    pub process_handle: ProcessHandle,
    pub base_address: usize,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct MemoryRegion {
    pub address: usize,
    pub size: usize,
    pub readable: bool,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct FloatMatch {
    pub address: usize,
    pub value: f32,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct PointerRangeMatch {
    pub location: usize,
    pub target: usize,
    pub offset: usize,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct RekordboxInstallation {
    pub app_path: PathBuf,
    pub version: Option<String>,
    pub offsets_version: Option<String>,
    pub signed: bool,
    pub get_task_allow: bool,
}

impl MacMemory {
    /// Find every occurrence of an exact byte sequence in readable Rekordbox
    /// memory. The scan is deliberately complete; callers persist the full
    /// address list before starting a pointer scan.
    pub fn scan_exact_bytes(&self, needle: &[u8]) -> Result<Vec<usize>, MemoryReadError> {
        if needle.is_empty() { return Ok(Vec::new()); }
        let mut matches = Vec::new();
        for region in self.memory_regions()?.into_iter().filter(|region| region.readable) {
            let mut offset = 0usize;
            let overlap = needle.len().saturating_sub(1);
            while offset < region.size {
                let body_size = SCAN_CHUNK_SIZE.min(region.size - offset);
                let read_size = (body_size + overlap).min(region.size - offset);
                let address = region.address + offset;
                if let Ok(bytes) = self.read_bytes(address, read_size) {
                    for (index, window) in bytes.windows(needle.len()).enumerate().take(body_size) {
                        if window == needle { matches.push(address + index); }
                    }
                }
                offset += body_size;
            }
        }
        matches.sort_unstable();
        matches.dedup();
        Ok(matches)
    }

    pub fn filter_exact_byte_addresses(
        &self,
        addresses: &[usize],
        needle: &[u8],
    ) -> Vec<usize> {
        addresses.iter().copied().filter(|address| {
            self.read_bytes(*address, needle.len()).is_ok_and(|bytes| bytes == needle)
        }).collect()
    }

    /// Locate NUL-terminated printable strings ending in `.DAT`. Rekordbox
    /// stores the ANLZ path as a C string; the returned address is the start
    /// of that string, which is the value targeted by the pointer workflow.
    pub fn scan_anlz_dat_strings(&self) -> Result<Vec<(usize, String)>, MemoryReadError> {
        let mut found = Vec::new();
        for region in self.memory_regions()?.into_iter().filter(|region| region.readable) {
            let mut offset = 0usize;
            while offset < region.size {
                let size = SCAN_CHUNK_SIZE.min(region.size - offset);
                let address = region.address + offset;
                if let Ok(bytes) = self.read_bytes(address, size) {
                    let mut start = 0usize;
                    while start < bytes.len() {
                        while start < bytes.len() && !(0x20..=0x7e).contains(&bytes[start]) { start += 1; }
                        let mut end = start;
                        while end < bytes.len() && (0x20..=0x7e).contains(&bytes[end]) { end += 1; }
                        if end > start + 4 && end - start <= 1024 && bytes[start..end].ends_with(b".DAT") {
                            if let Ok(value) = std::str::from_utf8(&bytes[start..end]) {
                                found.push((address + start, value.to_string()));
                            }
                        }
                        start = end.saturating_add(1);
                    }
                }
                offset += size;
            }
        }
        found.sort_unstable_by_key(|item| item.0);
        found.dedup_by_key(|item| item.0);
        Ok(found)
    }

    pub fn read_c_string(&self, address: usize, maximum: usize) -> Option<String> {
        let bytes = self.read_bytes(address, maximum).ok()?;
        let end = bytes.iter().position(|byte| *byte == 0).unwrap_or(bytes.len());
        std::str::from_utf8(&bytes[..end]).ok().map(str::to_owned)
    }

    /// Save every currently readable memory chunk for an exact UInt8
    /// transition scan. The binary snapshot is intentionally complete: later
    /// filtering does not depend on a capped set of initial zero-valued hits.
    pub fn write_u8_snapshot(&self, path: &Path) -> Result<usize, MemoryReadError> {
        let file = std::fs::File::create(path).map_err(|error| MemoryReadError {
            pointer: None, address: 0, detail: Some(error.to_string()),
            error_type: MemoryReadErrorType::ReadMemoryFailed,
        })?;
        let mut output = BufWriter::new(file);
        output.write_all(b"RKBXU8S1").map_err(io_memory_error)?;
        let mut chunks = 0usize;
        for region in self.memory_regions()?.into_iter().filter(|region| region.readable) {
            let mut offset = 0usize;
            while offset < region.size {
                let size = SCAN_CHUNK_SIZE.min(region.size - offset);
                let address = region.address + offset;
                if let Ok(bytes) = self.read_bytes(address, size) {
                    output.write_all(&(address as u64).to_le_bytes()).map_err(io_memory_error)?;
                    output.write_all(&(bytes.len() as u64).to_le_bytes()).map_err(io_memory_error)?;
                    output.write_all(&bytes).map_err(io_memory_error)?;
                    chunks += 1;
                }
                offset += size;
            }
        }
        output.flush().map_err(io_memory_error)?;
        Ok(chunks)
    }

    /// Compare a complete snapshot with current memory and save every address
    /// that made the requested exact UInt8 transition.
    pub fn filter_u8_snapshot_transition(&self, snapshot: &Path, before: u8, after: u8, output_path: &Path) -> Result<usize, MemoryReadError> {
        let mut input = BufReader::new(std::fs::File::open(snapshot).map_err(io_memory_error)?);
        let mut magic = [0u8; 8]; input.read_exact(&mut magic).map_err(io_memory_error)?;
        if &magic != b"RKBXU8S1" { return Err(io_memory_error(std::io::Error::new(std::io::ErrorKind::InvalidData, "Invalid UInt8 snapshot"))); }
        let mut output = BufWriter::new(std::fs::File::create(output_path).map_err(io_memory_error)?);
        let mut count = 0usize;
        loop {
            let mut address_raw = [0u8; 8];
            match input.read_exact(&mut address_raw) {
                Ok(()) => {},
                Err(error) if error.kind() == std::io::ErrorKind::UnexpectedEof => break,
                Err(error) => return Err(io_memory_error(error)),
            }
            let mut size_raw = [0u8; 8]; input.read_exact(&mut size_raw).map_err(io_memory_error)?;
            let address = u64::from_le_bytes(address_raw) as usize;
            let size = u64::from_le_bytes(size_raw) as usize;
            let mut old = vec![0u8; size]; input.read_exact(&mut old).map_err(io_memory_error)?;
            let Ok(current) = self.read_bytes(address, size) else { continue };
            for (index, (&old_value, &new_value)) in old.iter().zip(&current).enumerate() {
                if old_value == before && new_value == after {
                    writeln!(output, "0x{:X}", address + index).map_err(io_memory_error)?;
                    count += 1;
                }
            }
        }
        output.flush().map_err(io_memory_error)?;
        Ok(count)
    }

    pub fn filter_u8_address_file(&self, input_path: &Path, expected: u8, output_path: &Path) -> Result<(usize, Option<usize>), MemoryReadError> {
        let input = BufReader::new(std::fs::File::open(input_path).map_err(io_memory_error)?);
        let mut output = BufWriter::new(std::fs::File::create(output_path).map_err(io_memory_error)?);
        let mut count = 0usize; let mut sole = None;
        for line in input.lines().map_while(Result::ok) {
            let Some(address) = usize::from_str_radix(line.trim().trim_start_matches("0x"), 16).ok() else { continue };
            if self.read_bytes(address, 1).ok().and_then(|bytes| bytes.first().copied()) == Some(expected) {
                writeln!(output, "0x{address:X}").map_err(io_memory_error)?;
                count += 1; sole = Some(address);
            }
        }
        output.flush().map_err(io_memory_error)?;
        Ok((count, (count == 1).then_some(sole).flatten()))
    }
    /// Locate common Rekordbox installations and inspect their bundle metadata
    /// without requiring Rekordbox to be running or modifying its signature.
    pub fn detect_rekordbox_installation() -> Option<RekordboxInstallation> {
        let candidates = [
            Path::new("/Applications/rekordbox 7/rekordbox.app"),
            Path::new("/Applications/rekordbox 6/rekordbox.app"),
            Path::new("/Applications/rekordbox.app"),
        ];
        let app_path = candidates.iter().find(|path| path.is_dir())?.to_path_buf();
        let info_plist = app_path.join("Contents/Info.plist");
        let version = Command::new("/usr/bin/plutil")
            .args(["-extract", "CFBundleShortVersionString", "raw", "-o", "-"])
            .arg(&info_plist)
            .output()
            .ok()
            .filter(|output| output.status.success())
            .and_then(|output| String::from_utf8(output.stdout).ok())
            .map(|value| value.trim().to_string())
            .filter(|value| !value.is_empty());

        let signature_valid = Command::new("/usr/bin/codesign")
            .args(["--verify", "--deep", "--strict"])
            .arg(&app_path)
            .output()
            .is_ok_and(|output| output.status.success());
        let entitlement_text = Command::new("/usr/bin/codesign")
            .args(["-d", "--entitlements", "-"])
            .arg(&app_path)
            .output()
            .ok()
            .map(|output| {
                let mut data = output.stdout;
                data.extend(output.stderr);
                String::from_utf8_lossy(&data).into_owned()
            })
            .unwrap_or_default();
        let get_task_allow = entitlement_is_true(
            &entitlement_text,
            "com.apple.security.get-task-allow",
        );
        let offsets_version = version.as_deref().and_then(normalize_rekordbox_version);

        Some(RekordboxInstallation {
            app_path,
            version,
            offsets_version,
            signed: signature_valid,
            get_task_allow,
        })
    }

    pub fn new() -> Result<MacMemory, MemoryReadError> {
        Ok(MacMemory::from_process_name("rekordbox")?)
    }

    /// Find a process by name and get its handle
    /// Process name should be something like "rekordbox" or "Rekordbox"
    pub fn from_process_name(name: &str) -> Result<Self, MemoryError> {
        let mut sys = System::new();
        sys.refresh_processes(ProcessesToUpdate::All, true);

        // Find process by name (case insensitive)
        // Prefer exact match to avoid matching helper processes like "rekordboxAgent"
        let name_lower = name.to_lowercase();
        let process = sys
            .processes()
            .values()
            .find(|p| {
                p.name()
                    .to_str()
                    .map(|s| {
                        let pname = s.to_lowercase();
                        // Exact match or ends with the name (to match "/MacOS/rekordbox")
                        pname == name_lower || pname.ends_with(&format!("/{}", name_lower))
                    })
                    .unwrap_or(false)
            })
            .ok_or(MemoryError::ProcessNotFound)?;

        let pid = process.pid().as_u32() as Pid;
        eprintln!("Found Rekordbox process with PID: {}", pid);

        // Get task port for the process using task_for_pid
        let mut task: MachPort = 0;
        let result = unsafe { task_for_pid(mach_task_self(), pid, &mut task as *mut MachPort) };

        if result != 0 {
            eprintln!(
                "Failed to get task for PID {}: mach error code {}",
                pid, result
            );
            eprintln!();
            eprintln!("Make sure Rekordbox has been re-signed with get-task-allow!");
            eprintln!("Run: ./resign_rekordbox.sh");
            return Err(MemoryError::TaskAccessDenied);
        }

        eprintln!("Successfully got task port: {}", task);

        let process_handle = ProcessHandle { task };

        // Use TASK_DYLD_INFO to find the main binary's load address
        // without suspending the process (unlike vmmap)
        let base_address = MacMemory::discover_base_address(task)?;

        eprintln!("Discovered base address: 0x{:X}", base_address);

        Ok(MacMemory {
            process_handle,
            base_address,
        })
    }

    /// Discover the base address of the main binary via TASK_DYLD_INFO.
    /// Reads the dyld image list from the target process to find the
    /// first loaded image (the main executable) and returns its load address.
    fn discover_base_address(task: MachPort) -> Result<usize, MemoryError> {
        // 1. Get dyld_all_image_infos address from the task
        let mut dyld_info: TaskDyldInfo = unsafe { mem::zeroed() };
        let mut count = TASK_DYLD_INFO_COUNT;
        let result = unsafe { task_info(task, TASK_DYLD_INFO, &mut dyld_info, &mut count) };
        if result != 0 {
            eprintln!("task_info failed with error: {result}");
            return Err(MemoryError::ProcessNotFound);
        }

        let info_addr = dyld_info.all_image_info_addr;

        // 2. Read dyld_all_image_infos from the target process
        //    Layout: version (u32), infoArrayCount (u32), infoArray (u64 pointer)
        let mut header = [0u8; 16];
        let mut read_size: MachVmSize = 16;
        let result = unsafe {
            mach_vm_read_overwrite(
                task,
                info_addr,
                16,
                header.as_mut_ptr() as MachVmAddress,
                &mut read_size,
            )
        };
        if result != 0 {
            eprintln!("Failed to read dyld_all_image_infos: mach error {result}");
            return Err(MemoryError::ProcessNotFound);
        }

        let info_array_ptr = u64::from_ne_bytes(header[8..16].try_into().unwrap());

        // 3. Read the first dyld_image_info entry
        //    Layout: imageLoadAddress (u64), imageFilePath (u64), imageFileModDate (u64)
        let mut first_entry = [0u8; 8];
        read_size = 8;
        let result = unsafe {
            mach_vm_read_overwrite(
                task,
                info_array_ptr,
                8,
                first_entry.as_mut_ptr() as MachVmAddress,
                &mut read_size,
            )
        };
        if result != 0 {
            eprintln!("Failed to read dyld image info: mach error {result}");
            return Err(MemoryError::ProcessNotFound);
        }

        let base = u64::from_ne_bytes(first_entry) as usize;
        Ok(base)
    }

    /// Enumerate the target's virtual memory map. This is intentionally
    /// read-only and only exposes the information required by the scanner.
    pub fn memory_regions(&self) -> Result<Vec<MemoryRegion>, MemoryReadError> {
        let mut regions = Vec::new();
        let mut address: MachVmAddress = 0;

        loop {
            let mut region_address = address;
            let mut region_size: MachVmSize = 0;
            // vm_region_basic_info_data_64_t currently occupies nine natural_t
            // values. A larger buffer keeps this FFI boundary future-tolerant.
            let mut info = [0i32; 16];
            let mut info_count = info.len() as MachMsgTypeNumber;
            let mut object_name: MachPort = 0;
            let result = unsafe {
                mach_vm_region(
                    self.process_handle.task,
                    &mut region_address,
                    &mut region_size,
                    VM_REGION_BASIC_INFO_64,
                    info.as_mut_ptr(),
                    &mut info_count,
                    &mut object_name,
                )
            };

            if object_name != 0 {
                unsafe { mach_port_deallocate(mach_task_self(), object_name) };
            }
            if result == KERN_INVALID_ADDRESS {
                break;
            }
            if result != 0 {
                return Err(MemoryReadError {
                    pointer: None,
                    address: region_address as usize,
                    detail: Some(format!("mach_vm_region failed with error {result}")),
                    error_type: MemoryReadErrorType::ReadMemoryFailed,
                });
            }
            if region_size == 0 {
                break;
            }

            regions.push(MemoryRegion {
                address: region_address as usize,
                size: region_size as usize,
                readable: info[0] & VM_PROT_READ != 0,
            });

            let Some(next) = region_address.checked_add(region_size) else {
                break;
            };
            if next <= address {
                break;
            }
            address = next;
        }

        Ok(regions)
    }

    pub fn read_bytes(&self, address: usize, size: usize) -> Result<Vec<u8>, MemoryReadError> {
        let mut bytes = vec![0u8; size];
        let mut read_size: MachVmSize = 0;
        let result = unsafe {
            mach_vm_read_overwrite(
                self.process_handle.task,
                address as MachVmAddress,
                size as MachVmSize,
                bytes.as_mut_ptr() as MachVmAddress,
                &mut read_size,
            )
        };
        if result != 0 {
            return Err(MemoryReadError {
                pointer: None,
                address,
                detail: Some(format!("mach_vm_read_overwrite failed with error {result}")),
                error_type: MemoryReadErrorType::ReadMemoryFailed,
            });
        }
        bytes.truncate(read_size as usize);
        Ok(bytes)
    }

    /// Return the runtime address range occupied by file-backed segments of
    /// the main Mach-O image. Pointer-list roots must live in this range so
    /// they remain module-relative after ASLR.
    pub fn main_module_range(&self) -> Result<(usize, usize), MemoryReadError> {
        const MACH_HEADER_64_SIZE: usize = 32;
        const MH_MAGIC_64: u32 = 0xfeedfacf;
        const LC_SEGMENT_64: u32 = 0x19;

        let header = self.read_bytes(self.base_address, MACH_HEADER_64_SIZE)?;
        if header.len() != MACH_HEADER_64_SIZE
            || u32::from_ne_bytes(header[0..4].try_into().unwrap()) != MH_MAGIC_64
        {
            return Err(MemoryReadError {
                pointer: None,
                address: self.base_address,
                detail: Some("The Rekordbox main image is not a native 64-bit Mach-O".into()),
                error_type: MemoryReadErrorType::ReadMemoryFailed,
            });
        }
        let command_count = u32::from_ne_bytes(header[16..20].try_into().unwrap()) as usize;
        let command_bytes = u32::from_ne_bytes(header[20..24].try_into().unwrap()) as usize;
        let commands = self.read_bytes(self.base_address + MACH_HEADER_64_SIZE, command_bytes)?;
        let mut cursor = 0usize;
        let mut preferred_start = usize::MAX;
        let mut preferred_end = 0usize;
        for _ in 0..command_count {
            if cursor + 8 > commands.len() { break; }
            let command = u32::from_ne_bytes(commands[cursor..cursor + 4].try_into().unwrap());
            let size = u32::from_ne_bytes(commands[cursor + 4..cursor + 8].try_into().unwrap()) as usize;
            if size < 8 || cursor + size > commands.len() { break; }
            if command == LC_SEGMENT_64 && size >= 72 {
                let vm_address = u64::from_ne_bytes(commands[cursor + 24..cursor + 32].try_into().unwrap()) as usize;
                let vm_size = u64::from_ne_bytes(commands[cursor + 32..cursor + 40].try_into().unwrap()) as usize;
                let file_size = u64::from_ne_bytes(commands[cursor + 48..cursor + 56].try_into().unwrap()) as usize;
                if file_size > 0 && vm_size > 0 {
                    preferred_start = preferred_start.min(vm_address);
                    preferred_end = preferred_end.max(vm_address.saturating_add(vm_size));
                }
            }
            cursor += size;
        }
        if preferred_start == usize::MAX || preferred_end <= preferred_start {
            return Err(MemoryReadError {
                pointer: None,
                address: self.base_address,
                detail: Some("No file-backed Mach-O segments were found".into()),
                error_type: MemoryReadErrorType::ReadMemoryFailed,
            });
        }
        let slide = self.base_address.saturating_sub(preferred_start);
        Ok((slide + preferred_start, slide + preferred_end))
    }

    /// Find aligned f32 values in readable memory. Results are bounded so a
    /// malformed or overly broad query cannot exhaust the UI or process memory.
    pub fn scan_f32(
        &self,
        target: f32,
        tolerance: f32,
        max_matches: usize,
    ) -> Result<Vec<FloatMatch>, MemoryReadError> {
        let mut matches = Vec::new();
        for region in self
            .memory_regions()?
            .into_iter()
            .filter(|region| region.readable)
        {
            let mut offset = 0usize;
            while offset < region.size && matches.len() < max_matches {
                let chunk_size = SCAN_CHUNK_SIZE.min(region.size - offset);
                let address = region.address + offset;
                // Individual regions can become unreadable while the target is
                // running. Skip those chunks without aborting the whole scan.
                if let Ok(bytes) = self.read_bytes(address, chunk_size) {
                    for local_offset in find_f32_matches(&bytes, target, tolerance) {
                        matches.push(FloatMatch {
                            address: address + local_offset,
                            value: f32::from_ne_bytes(
                                bytes[local_offset..local_offset + 4].try_into().unwrap(),
                            ),
                        });
                        if matches.len() >= max_matches {
                            break;
                        }
                    }
                }
                offset += chunk_size;
            }
            if matches.len() >= max_matches {
                break;
            }
        }
        Ok(matches)
    }

    /// Find readable memory locations containing pointers to any target.
    pub fn scan_pointer_targets(
        &self,
        targets: &HashSet<usize>,
        max_matches: usize,
    ) -> Result<Vec<(usize, usize)>, MemoryReadError> {
        let mut matches = Vec::new();
        for region in self.memory_regions()?.into_iter().filter(|region| region.readable) {
            let mut offset = 0usize;
            while offset < region.size && matches.len() < max_matches {
                let chunk_size = SCAN_CHUNK_SIZE.min(region.size - offset);
                let address = region.address + offset;
                if let Ok(bytes) = self.read_bytes(address, chunk_size) {
                    for (index, raw) in bytes.chunks_exact(8).enumerate() {
                        let value = usize::from_ne_bytes(raw.try_into().unwrap());
                        if targets.contains(&value) {
                            matches.push((address + index * 8, value));
                            if matches.len() >= max_matches { break; }
                        }
                    }
                }
                offset += chunk_size;
            }
        }
        Ok(matches)
    }

    /// Find pointers whose value is at or below a target by at most
    /// `max_offset`, as required by a conventional reverse pointer scan.
    pub fn scan_pointer_ranges(
        &self,
        targets: &[usize],
        max_offset: usize,
        max_matches: usize,
    ) -> Result<Vec<PointerRangeMatch>, MemoryReadError> {
        let mut sorted_targets = targets.to_vec();
        sorted_targets.sort_unstable();
        sorted_targets.dedup();
        let mut matches = Vec::new();
        for region in self.memory_regions()?.into_iter().filter(|region| region.readable) {
            let mut region_offset = 0usize;
            while region_offset < region.size && matches.len() < max_matches {
                let chunk_size = SCAN_CHUNK_SIZE.min(region.size - region_offset);
                let address = region.address + region_offset;
                if let Ok(bytes) = self.read_bytes(address, chunk_size) {
                    for (index, raw) in bytes.chunks_exact(8).enumerate() {
                        let value = usize::from_ne_bytes(raw.try_into().unwrap());
                        let first = sorted_targets.partition_point(|target| *target < value);
                        for target in sorted_targets[first..].iter().take_while(|target| {
                            target.saturating_sub(value) <= max_offset
                        }) {
                            matches.push(PointerRangeMatch {
                                location: address + index * 8,
                                target: *target,
                                offset: target - value,
                            });
                            if matches.len() >= max_matches { break; }
                        }
                        if matches.len() >= max_matches { break; }
                    }
                }
                region_offset += chunk_size;
            }
        }
        Ok(matches)
    }
}

fn normalize_rekordbox_version(version: &str) -> Option<String> {
    let components: Vec<&str> = version.split('.').take(3).collect();
    (components.len() == 3 && components.iter().all(|part| part.parse::<u32>().is_ok()))
        .then(|| components.join("."))
}

fn entitlement_is_true(output: &str, key: &str) -> bool {
    let Some((_, after_key)) = output.split_once(&format!("[Key] {key}")) else {
        return false;
    };
    let value_block = after_key.split("[Key]").next().unwrap_or(after_key);
    value_block.contains("[Bool] true") || value_block.contains("<true/>")
}

fn find_f32_matches(bytes: &[u8], target: f32, tolerance: f32) -> Vec<usize> {
    bytes
        .chunks_exact(4)
        .enumerate()
        .filter_map(|(index, raw)| {
            let value = f32::from_ne_bytes(raw.try_into().unwrap());
            (value.is_finite() && (value - target).abs() <= tolerance).then_some(index * 4)
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::{entitlement_is_true, find_f32_matches, normalize_rekordbox_version};

    #[test]
    fn finds_aligned_float_values_with_tolerance() {
        let mut bytes = Vec::new();
        bytes.extend_from_slice(&100.0f32.to_ne_bytes());
        bytes.extend_from_slice(&128.001f32.to_ne_bytes());
        bytes.extend_from_slice(&128.2f32.to_ne_bytes());

        assert_eq!(find_f32_matches(&bytes, 128.0, 0.01), vec![4]);
    }

    #[test]
    fn ignores_nan_values() {
        assert!(find_f32_matches(&f32::NAN.to_ne_bytes(), f32::NAN, 0.0).is_empty());
    }

    #[test]
    fn normalizes_rekordbox_build_version_for_offsets() {
        assert_eq!(
            normalize_rekordbox_version("7.2.18.0311"),
            Some("7.2.18".to_string())
        );
        assert_eq!(normalize_rekordbox_version("invalid"), None);
    }

    #[test]
    fn reads_boolean_entitlement_from_codesign_output() {
        let output = "[Key] com.apple.security.get-task-allow\n[Value]\n[Bool] true\n[Key] next";
        assert!(entitlement_is_true(output, "com.apple.security.get-task-allow"));
        assert!(!entitlement_is_true(output, "missing"));
    }
}

impl MemBackend for MacMemory {
    /// Read a value of type T from the process at the given address using mach_vm_read_overwrite
    fn read<T>(&self, address: usize) -> Result<T, MemoryReadError> {
        let mut value: T = unsafe { mem::zeroed() };
        let size = mem::size_of::<T>();
        let mut read_size: MachVmSize = size as MachVmSize;

        let result = unsafe {
            mach_vm_read_overwrite(
                self.process_handle.task,
                address as MachVmAddress,
                size as MachVmSize,
                &mut value as *mut T as MachVmAddress,
                &mut read_size,
            )
        };

        if result != 0 {
            return Err(MemoryReadError {
                pointer: None,
                address,
                detail: Some(format!("mach error: {result}")),
                error_type: MemoryReadErrorType::ReadMemoryFailed,
            });

            // return Err(MemoryError::ReadFailed(format!(
            //             "address: 0x{:X}, mach error: {}",
            //             address, result
            // )));
        }

        Ok(value)
    }

    fn get_base_offset(&self) -> usize {
        self.base_address
    }
}
