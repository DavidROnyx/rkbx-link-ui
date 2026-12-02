import SwiftUI
import AppKit
import Darwin

struct ConfigEntry: Identifiable, Hashable {
    let id: String
    var key: String
    var value: String
    var section: String
}

struct LocalNetworkAddress: Identifiable, Hashable {
    let interfaceName: String
    let address: String
    var id: String { "\(interfaceName)-\(address)" }
}

struct OSCDestinationDraft: Identifiable, Hashable {
    let id: UUID
    var address: String
    var port: String

    init(id: UUID = UUID(), address: String, port: String) {
        self.id = id
        self.address = address
        self.port = port
    }
}

struct OSCEvent: Identifiable {
    let address: String
    var type: String
    var value: String
    var destination: String
    var updatedAt: Date
    var count: Int
    var id: String { address }
}

struct OffsetTemplateField: Identifiable, Codable {
    let field: String
    let deck: Int
    let path: String
    let address: String
    let value: String
    let candidate: Bool
    var id: String { "\(field)-\(deck)" }
}

private struct SavedCalibration: Codable {
    var rekordboxVersion: String?
    var rekordboxPID: Int32?
    var deck1Initial: [String]
    var deck2Initial: [String]
    var deck1Candidates: [String]
    var deck2Candidates: [String]
    var deck1InitialCaptured: Bool
    var deck2InitialCaptured: Bool
    var deck1BPMFiltered: Bool
    var deck2BPMFiltered: Bool
    var deck1Verified: Bool
    var deck2Verified: Bool
    var deck1LastBPM: String
    var deck2LastBPM: String
    var deck1PointerPaths: [String]
    var deck2PointerPaths: [String]
    var deck1ConfirmedAddress: String
    var deck2ConfirmedAddress: String
    var deck1ConfirmedValue: String
    var deck2ConfirmedValue: String
    var stableRootOffset: String
    var deck1TrackPreview: String
    var deck2TrackPreview: String
    var blindDeckBPMCandidates: [[String]]?
    var blindDeckBPMCaptured: [Bool]?
    var blindDeckPositionMoving: [Bool]?
    var blindDeckPositionPaused: [Bool]?
    var templateSourceVersion: String?
    var templateFields: [OffsetTemplateField]?
    var confirmedTemplateFieldIDs: Set<String>?
    var generatedOffsetsEntry: String?
    var commonDeckRoots: [String]?
    var selectedCommonDeckRoot: String?
    var selectedCommonDeckPath: String?
    var commonDeckRootValidationCount: Int?
    var deckStructurePointerListPath: String?
    var deckStructurePointerPathCount: Int?
    var deckStructurePointerRescanCount: Int?
    var masterIndexSnapshotPath: String?
    var masterIndexCandidatePath: String?
    var masterIndexCandidateCount: Int?
    var masterIndexAddress: String?
    var masterIndexPointerListPath: String?
    var masterIndexPointerPathCount: Int?
    var masterIndexPointerRescanCount: Int?
    var relativeMasterIndexConfirmations: Set<Int>?
    var relativeMasterIndexPath: String?
    var masterIndexStablePointerPath: String?
    var savedMasterBPMPointerListPath: String?
    var savedMasterBPMPointerPathCount: Int?
    var savedMasterBPMPointerRescanCount: Int?
    var savedMasterBPMBestPath: String?
    var savedMasterBPMStablePath: String?
    var savedMasterBPMLiveValue: String?
    var savedMasterBPMLiveAddress: String?
    var savedValidatedMasterBPMPath: String?
    var savedValidatedMasterBPMAddress: String?
    var savedValidatedMasterBPMValue: String?
    var trackInfoAddressListPath: String?
    var trackInfoCandidateCount: Int?
    var trackInfoPointerListPath: String?
    var trackInfoPointerPathCount: Int?
    var trackInfoPointerRescanCount: Int?
    var trackInfoStablePointerPath: String?
    var trackInfoFourDecksValidated: Bool?
    var trackInfoFirstObservedValues: [String]?
    var anlzAddressListPath: String?
    var anlzPointerSnapshotPath: String?
    var anlzCandidateCount: Int?
    var anlzPointerListPath: String?
    var anlzPointerPathCount: Int?
    var anlzPointerRescanCount: Int?
    var anlzStablePointerPath: String?
    var anlzFourDecksValidated: Bool?
}

@MainActor
final class AppModel: ObservableObject {
    @Published var isRunning = false
    @Published var logs: [String] = []
    @Published var oscEvents: [OSCEvent] = []
    @Published var configEntries: [ConfigEntry] = []
    @Published var status = "Stopped"
    @Published var configError: String?
    @Published var localNetworkAddresses: [LocalNetworkAddress] = []
    @Published var selectedOSCSourceAddress = ""
    @Published var oscSourcePort = "4450"
    @Published var oscDestinations: [OSCDestinationDraft] = []
    @Published var networkConfigurationMessage: String?
    @Published var rekordboxPath: String?
    @Published var rekordboxVersion: String?
    @Published var isRekordboxVersionSupported = false
    @Published var hasRekordboxMemoryAccess = false
    @Published var isRekordboxSignatureValid = false
    @Published var isRekordboxRunning = false
    @Published var isSigningRekordbox = false
    @Published var signingMessage: String?
    @Published var memoryAccessDetail = "Launch Rekordbox to test memory access."
    @Published var isScanningMemory = false
    @Published var scannerMessage = ""
    @Published var scannerResults: [String] = []
    @Published var deck1InitialCaptured = false
    @Published var deck2InitialCaptured = false
    @Published var deck1Verified = false
    @Published var deck2Verified = false
    @Published var deck1BPMFiltered = false
    @Published var deck2BPMFiltered = false
    @Published var deck1CandidateCount = 0
    @Published var deck2CandidateCount = 0
    @Published var deck1InitialCandidateCount = 0
    @Published var deck2InitialCandidateCount = 0
    @Published var deck1ConfirmedAddress = ""
    @Published var deck2ConfirmedAddress = ""
    @Published var deck1ConfirmedValue = ""
    @Published var deck2ConfirmedValue = ""
    @Published var stableRootOffset = ""
    @Published var deck1TrackPreview = ""
    @Published var deck2TrackPreview = ""
    @Published var canRetryBroadPointerSearch = false
    @Published var deck1PointerPaths: [String] = []
    @Published var deck2PointerPaths: [String] = []
    @Published var pointerScanProgress = ""
    @Published var pointerPathsNeedRestartValidation = false
    @Published var rustPointerListPath = ""
    @Published var rustPointerPathCount = 0
    @Published var rustPointerTestedCount = 0
    @Published var rustPointerRescanCount = 0
    @Published var rustBestPointerPath = ""
    @Published var rustStablePointerPath = ""
    @Published var rustPreferredPathRepeated = false
    @Published var rustLivePointerValue = ""
    @Published var rustLivePointerAddress = ""
    @Published var configuredMasterBPMValue = ""
    @Published var configuredMasterBPMAddress = ""
    @Published var configuredMasterDeck = ""
    @Published var discoveredPathMatchesConfiguration = false
    @Published var diagnosticAgreementValueCount = 0
    @Published var knownLayoutResults: [String] = []
    @Published var isInspectingKnownLayout = false
    @Published var knownANLZBeatgridCount = 0
    @Published var knownANLZPhraseCount = 0
    @Published var blindDeckBPMCandidates: [[String]] = Array(repeating: [], count: 4)
    @Published var blindDeckBPMCaptured: [Bool] = Array(repeating: false, count: 4)
    @Published var blindDeckPositionMoving: [Bool] = Array(repeating: false, count: 4)
    @Published var blindDeckPositionPaused: [Bool] = Array(repeating: false, count: 4)
    @Published var commonDeckRoots: [String] = []
    @Published var selectedCommonDeckRoot = ""
    @Published var selectedCommonDeckPath = ""
    @Published var commonDeckRootValidationCount = 0
    @Published var commonDeckLiveValues: [String] = Array(repeating: "", count: 4)
    @Published var deckStructurePointerListPath = ""
    @Published var deckStructurePointerPathCount = 0
    @Published var deckStructurePointerRescanCount = 0
    @Published var masterIndexSnapshotPath = ""
    @Published var masterIndexCandidatePath = ""
    @Published var masterIndexCandidateCount = 0
    @Published var masterIndexAddress = ""
    @Published var masterIndexPointerListPath = ""
    @Published var masterIndexPointerPathCount = 0
    @Published var masterIndexPointerRescanCount = 0
    @Published var relativeMasterIndexConfirmations: Set<Int> = []
    @Published var relativeMasterIndexPath = ""
    @Published var masterIndexStablePointerPath = ""
    @Published var trackInfoAddressListPath = ""
    @Published var trackInfoCandidateCount = 0
    @Published var trackInfoPointerListPath = ""
    @Published var trackInfoPointerPathCount = 0
    @Published var trackInfoPointerRescanCount = 0
    @Published var trackInfoStablePointerPath = ""
    @Published var trackInfoFourDecksValidated = false
    @Published var trackInfoFirstObservedValues: [String] = []
    @Published var anlzAddressListPath = ""
    @Published var anlzPointerSnapshotPath = ""
    @Published var anlzCandidateCount = 0
    @Published var anlzPointerListPath = ""
    @Published var anlzPointerPathCount = 0
    @Published var anlzPointerRescanCount = 0
    @Published var anlzStablePointerPath = ""
    @Published var anlzFourDecksValidated = false
    @Published var validatedMasterBPMPath = ""
    @Published var validatedMasterBPMAddress = ""
    @Published var validatedMasterBPMValue = ""
    @Published var templateSourceVersion = ""
    @Published var templateFields: [OffsetTemplateField] = []
    @Published var confirmedTemplateFieldIDs: Set<String> = []
    @Published var generatedOffsetsEntry = ""
    @Published var isValidatingTemplate = false
    @Published var rustConfirmedLiveValueCount = 0
    @Published var isMonitoringPointer = false

    var hasAnchoredTrackInfoPointerList: Bool {
        guard !trackInfoPointerListPath.isEmpty,
              let header = try? String(contentsOfFile: trackInfoPointerListPath, encoding: .utf8) else { return false }
        return header.contains("METHOD\ttrackinfo-local-structure-spider")
    }

    var anchoredTrackInfoPathCount: Int {
        hasAnchoredTrackInfoPointerList ? Self.pointerCount(in: trackInfoPointerListPath) : 0
    }

    var hasUnsavedNetworkConfiguration: Bool {
        selectedOSCSourceAddress.trimmingCharacters(in: .whitespacesAndNewlines) != savedNetworkSourceAddress
            || oscSourcePort.trimmingCharacters(in: .whitespacesAndNewlines) != savedNetworkSourcePort
            || normalizedNetworkDestinations != savedNetworkDestinations
    }

    private var normalizedNetworkDestinations: [String] {
        oscDestinations.map {
            "\($0.address.trimmingCharacters(in: .whitespacesAndNewlines)):\($0.port.trimmingCharacters(in: .whitespacesAndNewlines))"
        }
    }

    let projectDirectory: URL
    let configURL: URL
    private var process: Process?
    private var signingProcess: Process?
    private var signingWorkingDirectory: URL?
    private var pointerScanProcess: Process?
    private var pointerMonitorProcess: Process?
    private var pointerMonitorRemainder = ""
    private var stdoutRemainder = ""
    private var savedNetworkSourceAddress = ""
    private var savedNetworkSourcePort = ""
    private var savedNetworkDestinations: [String] = []
    private var rawConfig = ""
    private var deck1CandidateAddresses = Set<String>()
    private var deck2CandidateAddresses = Set<String>()
    private var deck1InitialAddresses = Set<String>()
    private var deck2InitialAddresses = Set<String>()
    private var deck1LastBPM = ""
    private var deck2LastBPM = ""
    private var confirmedLivePointerValues = Set<String>()
    private var diagnosticAgreementValues = Set<String>()
    private var lastLivePointerPath = ""

    init() {
        projectDirectory = Self.locateProjectDirectory()
        configURL = projectDirectory.appendingPathComponent("config")
        rustPointerListPath = UserDefaults.standard.string(forKey: "rustScanner.pointerListPath") ?? ""
        rustPointerRescanCount = UserDefaults.standard.integer(forKey: "rustScanner.rescanCount")
        rustBestPointerPath = UserDefaults.standard.string(forKey: "rustScanner.bestPath") ?? ""
        // A previous version treated repeated ranking as live validation. Do
        // not restore that state: validation now requires independent reads.
        rustStablePointerPath = ""
        UserDefaults.standard.removeObject(forKey: "rustScanner.stablePath")
        if !rustPointerListPath.isEmpty {
            rustPointerPathCount = Self.pointerCount(in: rustPointerListPath)
        }
        loadConfig()
        refreshLocalNetworkAddresses()
        loadNetworkConfiguration()
        refreshRekordboxStatus()
        restoreCalibrationState()
    }

    private var calibrationStateURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("RKBX Link UI", isDirectory: true)
            .appendingPathComponent("calibration-state.json")
    }

    private func currentRekordboxPID() -> Int32? {
        if let pid = NSRunningApplication.runningApplications(withBundleIdentifier: "com.pioneerdj.rekordboxdj")
            .first?.processIdentifier { return pid }
        let task = Process()
        let pipe = Pipe()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
        task.arguments = ["-x", "rekordbox"]
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        guard (try? task.run()) != nil else { return nil }
        task.waitUntilExit()
        let text = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        return text.split(whereSeparator: { $0.isWhitespace }).first.flatMap { Int32(String($0)) }
    }

    private func saveCalibrationState() {
        let state = SavedCalibration(
            rekordboxVersion: rekordboxVersion,
            rekordboxPID: currentRekordboxPID(),
            deck1Initial: deck1InitialAddresses.sorted(), deck2Initial: deck2InitialAddresses.sorted(),
            deck1Candidates: deck1CandidateAddresses.sorted(), deck2Candidates: deck2CandidateAddresses.sorted(),
            deck1InitialCaptured: deck1InitialCaptured, deck2InitialCaptured: deck2InitialCaptured,
            deck1BPMFiltered: deck1BPMFiltered, deck2BPMFiltered: deck2BPMFiltered,
            deck1Verified: deck1Verified, deck2Verified: deck2Verified,
            deck1LastBPM: deck1LastBPM, deck2LastBPM: deck2LastBPM,
            deck1PointerPaths: deck1PointerPaths, deck2PointerPaths: deck2PointerPaths,
            deck1ConfirmedAddress: deck1ConfirmedAddress, deck2ConfirmedAddress: deck2ConfirmedAddress,
            deck1ConfirmedValue: deck1ConfirmedValue, deck2ConfirmedValue: deck2ConfirmedValue,
            stableRootOffset: stableRootOffset,
            deck1TrackPreview: deck1TrackPreview, deck2TrackPreview: deck2TrackPreview,
            blindDeckBPMCandidates: blindDeckBPMCandidates,
            blindDeckBPMCaptured: blindDeckBPMCaptured,
            blindDeckPositionMoving: blindDeckPositionMoving,
            blindDeckPositionPaused: blindDeckPositionPaused,
            templateSourceVersion: templateSourceVersion,
            templateFields: templateFields,
            confirmedTemplateFieldIDs: confirmedTemplateFieldIDs,
            generatedOffsetsEntry: generatedOffsetsEntry,
            commonDeckRoots: commonDeckRoots,
            selectedCommonDeckRoot: selectedCommonDeckRoot,
            selectedCommonDeckPath: selectedCommonDeckPath,
            commonDeckRootValidationCount: commonDeckRootValidationCount,
            deckStructurePointerListPath: deckStructurePointerListPath,
            deckStructurePointerPathCount: deckStructurePointerPathCount,
            deckStructurePointerRescanCount: deckStructurePointerRescanCount
            , masterIndexSnapshotPath: masterIndexSnapshotPath
            , masterIndexCandidatePath: masterIndexCandidatePath
            , masterIndexCandidateCount: masterIndexCandidateCount
            , masterIndexAddress: masterIndexAddress
            , masterIndexPointerListPath: masterIndexPointerListPath
            , masterIndexPointerPathCount: masterIndexPointerPathCount
            , masterIndexPointerRescanCount: masterIndexPointerRescanCount
            , relativeMasterIndexConfirmations: relativeMasterIndexConfirmations
            , relativeMasterIndexPath: relativeMasterIndexPath
            , masterIndexStablePointerPath: masterIndexStablePointerPath
            , savedMasterBPMPointerListPath: rustPointerListPath
            , savedMasterBPMPointerPathCount: rustPointerPathCount
            , savedMasterBPMPointerRescanCount: rustPointerRescanCount
            , savedMasterBPMBestPath: rustBestPointerPath
            , savedMasterBPMStablePath: rustStablePointerPath
            , savedMasterBPMLiveValue: rustLivePointerValue
            , savedMasterBPMLiveAddress: rustLivePointerAddress
            , savedValidatedMasterBPMPath: validatedMasterBPMPath
            , savedValidatedMasterBPMAddress: validatedMasterBPMAddress
            , savedValidatedMasterBPMValue: validatedMasterBPMValue
            , trackInfoAddressListPath: trackInfoAddressListPath
            , trackInfoCandidateCount: trackInfoCandidateCount
            , trackInfoPointerListPath: trackInfoPointerListPath
            , trackInfoPointerPathCount: trackInfoPointerPathCount
            , trackInfoPointerRescanCount: trackInfoPointerRescanCount
            , trackInfoStablePointerPath: trackInfoStablePointerPath
            , trackInfoFourDecksValidated: trackInfoFourDecksValidated
            , trackInfoFirstObservedValues: trackInfoFirstObservedValues
            , anlzAddressListPath: anlzAddressListPath
            , anlzPointerSnapshotPath: anlzPointerSnapshotPath
            , anlzCandidateCount: anlzCandidateCount
            , anlzPointerListPath: anlzPointerListPath
            , anlzPointerPathCount: anlzPointerPathCount
            , anlzPointerRescanCount: anlzPointerRescanCount
            , anlzStablePointerPath: anlzStablePointerPath
            , anlzFourDecksValidated: anlzFourDecksValidated
        )
        do {
            try FileManager.default.createDirectory(at: calibrationStateURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(state).write(to: calibrationStateURL, options: .atomic)
        } catch {
            appendLog("[Interface] Unable to save calibration state: \(error.localizedDescription)")
        }
    }

    private func restoreCalibrationState() {
        guard let data = try? Data(contentsOf: calibrationStateURL),
              let state = try? JSONDecoder().decode(SavedCalibration.self, from: data) else { return }
        guard state.rekordboxVersion == rekordboxVersion else {
            let savedVersion = state.rekordboxVersion ?? "an earlier version"
            resetCalibration()
            scannerMessage = "Calibration data for Rekordbox \(savedVersion) was cleared because Rekordbox \(rekordboxVersion ?? "unknown") is installed."
            return
        }
        let pid = currentRekordboxPID()
        if state.rekordboxPID != pid {
            deck1PointerPaths = state.deck1PointerPaths
            deck2PointerPaths = state.deck2PointerPaths
            templateSourceVersion = state.templateSourceVersion ?? ""
            templateFields = state.templateFields ?? []
            confirmedTemplateFieldIDs = []
            generatedOffsetsEntry = state.generatedOffsetsEntry ?? ""
            commonDeckRoots = state.commonDeckRoots ?? []
            selectedCommonDeckRoot = state.selectedCommonDeckRoot ?? ""
            selectedCommonDeckPath = state.selectedCommonDeckPath ?? ""
            commonDeckRootValidationCount = 0
            deckStructurePointerListPath = state.deckStructurePointerListPath ?? ""
            deckStructurePointerPathCount = state.deckStructurePointerPathCount ?? 0
            deckStructurePointerRescanCount = 0
            masterIndexPointerListPath = state.masterIndexPointerListPath ?? ""
            masterIndexPointerPathCount = state.masterIndexPointerPathCount ?? 0
            masterIndexPointerRescanCount = state.masterIndexPointerRescanCount ?? 0
            masterIndexStablePointerPath = state.masterIndexStablePointerPath ?? ""
            rustPointerListPath = state.savedMasterBPMPointerListPath ?? ""
            rustPointerPathCount = state.savedMasterBPMPointerPathCount ?? 0
            rustPointerRescanCount = state.savedMasterBPMPointerRescanCount ?? 0
            rustBestPointerPath = state.savedMasterBPMBestPath ?? ""
            rustStablePointerPath = state.savedMasterBPMStablePath ?? ""
            rustLivePointerValue = ""
            rustLivePointerAddress = ""
            validatedMasterBPMPath = state.savedValidatedMasterBPMPath ?? ""
            validatedMasterBPMAddress = ""
            validatedMasterBPMValue = ""
            trackInfoPointerListPath = state.trackInfoPointerListPath ?? ""
            trackInfoPointerPathCount = state.trackInfoPointerPathCount ?? 0
            trackInfoPointerRescanCount = state.trackInfoPointerRescanCount ?? 0
            trackInfoStablePointerPath = state.trackInfoStablePointerPath ?? ""
            trackInfoFourDecksValidated = state.trackInfoFourDecksValidated ?? false
            trackInfoFirstObservedValues = state.trackInfoFirstObservedValues ?? []
            if trackInfoFourDecksValidated && trackInfoPointerRescanCount < 2 {
                trackInfoFourDecksValidated = false
                templateFields.removeAll { $0.field == "track_info" }
            }
            anlzPointerListPath = state.anlzPointerListPath ?? ""
            anlzPointerSnapshotPath = state.anlzPointerSnapshotPath ?? ""
            anlzPointerPathCount = state.anlzPointerPathCount ?? 0
            anlzPointerRescanCount = state.anlzPointerRescanCount ?? 0
            anlzStablePointerPath = state.anlzStablePointerPath ?? ""
            anlzFourDecksValidated = state.anlzFourDecksValidated ?? false
            pointerPathsNeedRestartValidation = !deck1PointerPaths.isEmpty || !deck2PointerPaths.isEmpty
            scannerMessage = pid == nil
                ? "Saved calibration results restored. Launch Rekordbox to refresh live addresses."
                : "Rekordbox restarted. Saved paths and results were restored; absolute live addresses must now be refreshed."
            restoreMasterBPMPointerListIfNeeded()
            return
        }
        deck1InitialAddresses = Set(state.deck1Initial); deck2InitialAddresses = Set(state.deck2Initial)
        deck1CandidateAddresses = Set(state.deck1Candidates); deck2CandidateAddresses = Set(state.deck2Candidates)
        deck1InitialCaptured = state.deck1InitialCaptured; deck2InitialCaptured = state.deck2InitialCaptured
        deck1BPMFiltered = state.deck1BPMFiltered; deck2BPMFiltered = state.deck2BPMFiltered
        deck1Verified = state.deck1Verified; deck2Verified = state.deck2Verified
        deck1LastBPM = state.deck1LastBPM; deck2LastBPM = state.deck2LastBPM
        deck1PointerPaths = state.deck1PointerPaths; deck2PointerPaths = state.deck2PointerPaths
        deck1ConfirmedAddress = state.deck1ConfirmedAddress; deck2ConfirmedAddress = state.deck2ConfirmedAddress
        deck1ConfirmedValue = state.deck1ConfirmedValue; deck2ConfirmedValue = state.deck2ConfirmedValue
        stableRootOffset = state.stableRootOffset
        deck1TrackPreview = state.deck1TrackPreview; deck2TrackPreview = state.deck2TrackPreview
        if let value = state.blindDeckBPMCandidates, value.count == 4 { blindDeckBPMCandidates = value }
        if let value = state.blindDeckBPMCaptured, value.count == 4 { blindDeckBPMCaptured = value }
        if let value = state.blindDeckPositionMoving, value.count == 4 { blindDeckPositionMoving = value }
        if let value = state.blindDeckPositionPaused, value.count == 4 { blindDeckPositionPaused = value }
        templateSourceVersion = state.templateSourceVersion ?? ""
        templateFields = state.templateFields ?? []
        confirmedTemplateFieldIDs = state.confirmedTemplateFieldIDs ?? []
        generatedOffsetsEntry = state.generatedOffsetsEntry ?? ""
        commonDeckRoots = state.commonDeckRoots ?? []
        selectedCommonDeckRoot = state.selectedCommonDeckRoot ?? ""
        selectedCommonDeckPath = state.selectedCommonDeckPath ?? ""
        commonDeckRootValidationCount = state.commonDeckRootValidationCount ?? 0
        deckStructurePointerListPath = state.deckStructurePointerListPath ?? ""
        deckStructurePointerPathCount = state.deckStructurePointerPathCount ?? 0
        deckStructurePointerRescanCount = state.deckStructurePointerRescanCount ?? 0
        masterIndexSnapshotPath = state.masterIndexSnapshotPath ?? ""
        masterIndexCandidatePath = state.masterIndexCandidatePath ?? ""
        masterIndexCandidateCount = state.masterIndexCandidateCount ?? 0
        masterIndexAddress = state.masterIndexAddress ?? ""
        masterIndexPointerListPath = state.masterIndexPointerListPath ?? ""
        masterIndexPointerPathCount = state.masterIndexPointerPathCount ?? 0
        masterIndexPointerRescanCount = state.masterIndexPointerRescanCount ?? 0
        relativeMasterIndexConfirmations = state.relativeMasterIndexConfirmations ?? []
        relativeMasterIndexPath = state.relativeMasterIndexPath ?? ""
        masterIndexStablePointerPath = state.masterIndexStablePointerPath ?? ""
        rustPointerListPath = state.savedMasterBPMPointerListPath ?? ""
        rustPointerPathCount = state.savedMasterBPMPointerPathCount ?? 0
        rustPointerRescanCount = state.savedMasterBPMPointerRescanCount ?? 0
        rustBestPointerPath = state.savedMasterBPMBestPath ?? ""
        rustStablePointerPath = state.savedMasterBPMStablePath ?? ""
        rustLivePointerValue = state.savedMasterBPMLiveValue ?? ""
        rustLivePointerAddress = state.savedMasterBPMLiveAddress ?? ""
        validatedMasterBPMPath = state.savedValidatedMasterBPMPath ?? ""
        validatedMasterBPMAddress = state.savedValidatedMasterBPMAddress ?? ""
        validatedMasterBPMValue = state.savedValidatedMasterBPMValue ?? ""
        trackInfoAddressListPath = state.trackInfoAddressListPath ?? ""
        trackInfoCandidateCount = state.trackInfoCandidateCount ?? 0
        trackInfoPointerListPath = state.trackInfoPointerListPath ?? ""
        trackInfoPointerPathCount = state.trackInfoPointerPathCount ?? 0
        trackInfoPointerRescanCount = state.trackInfoPointerRescanCount ?? 0
        trackInfoStablePointerPath = state.trackInfoStablePointerPath ?? ""
        trackInfoFourDecksValidated = state.trackInfoFourDecksValidated ?? false
        trackInfoFirstObservedValues = state.trackInfoFirstObservedValues ?? []
        if trackInfoFourDecksValidated && trackInfoPointerRescanCount < 2 {
            trackInfoFourDecksValidated = false
            templateFields.removeAll { $0.field == "track_info" }
        }
        anlzAddressListPath = state.anlzAddressListPath ?? ""
        anlzPointerSnapshotPath = state.anlzPointerSnapshotPath ?? ""
        anlzCandidateCount = state.anlzCandidateCount ?? 0
        anlzPointerListPath = state.anlzPointerListPath ?? ""
        anlzPointerPathCount = state.anlzPointerPathCount ?? 0
        anlzPointerRescanCount = state.anlzPointerRescanCount ?? 0
        anlzStablePointerPath = state.anlzStablePointerPath ?? ""
        anlzFourDecksValidated = state.anlzFourDecksValidated ?? false
        deck1InitialCandidateCount = deck1InitialAddresses.count; deck2InitialCandidateCount = deck2InitialAddresses.count
        deck1CandidateCount = deck1CandidateAddresses.count; deck2CandidateCount = deck2CandidateAddresses.count
        scannerMessage = pid.map { "Calibration session restored for the currently running Rekordbox process (PID \($0))." }
            ?? "Saved calibration session restored. Launch Rekordbox to refresh live values."
        restoreMasterBPMPointerListIfNeeded()
    }

    private func restoreMasterBPMPointerListIfNeeded() {
        guard rustPointerListPath.isEmpty,
              let files = try? FileManager.default.contentsOfDirectory(at: pointerListsDirectory, includingPropertiesForKeys: nil) else { return }
        let rescans = files.compactMap { url -> (Int, URL)? in
            let name = url.deletingPathExtension().lastPathComponent
            guard name.hasPrefix("master-rescan-"), let count = Int(name.dropFirst("master-rescan-".count)) else { return nil }
            return (count, url)
        }
        guard let latest = rescans.max(by: { $0.0 < $1.0 }) else { return }
        rustPointerListPath = latest.1.path
        rustPointerRescanCount = latest.0
        rustPointerPathCount = Self.pointerCount(in: latest.1.path)
        if let preferred = preferredMasterBPMPath() {
            rustBestPointerPath = "\(preferred.root) \(preferred.offsets)"
            if latest.0 >= 2 { rustStablePointerPath = rustBestPointerPath }
        }
    }

    static func locateProjectDirectory() -> URL {
        let fm = FileManager.default
        var candidates: [URL] = []
        if let configured = ProcessInfo.processInfo.environment["RKBX_LINK_UI_HOME"] ??
            ProcessInfo.processInfo.environment["RKBX_LINK_HOME"] {
            candidates.append(URL(fileURLWithPath: configured))
        }
        candidates.append(URL(fileURLWithPath: fm.currentDirectoryPath))
        var executable = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL
        for _ in 0..<6 {
            executable.deleteLastPathComponent()
            candidates.append(executable)
        }
        if let developmentDirectory = candidates.first(where: {
            fm.fileExists(atPath: $0.appendingPathComponent("Cargo.toml").path) ||
            (fm.fileExists(atPath: $0.appendingPathComponent("config").path) &&
             (fm.isExecutableFile(atPath: $0.appendingPathComponent("rkbx-link-ui").path) ||
              fm.isExecutableFile(atPath: $0.appendingPathComponent("rkbx_link").path)))
        }) {
            return developmentDirectory
        }

        // A signed .app should be treated as read-only. Seed a writable runtime
        // directory on first launch, then keep the user's configuration there.
        if let resources = Bundle.main.resourceURL {
            let packagedEngine = resources.appendingPathComponent("engine")
            let supportRoot = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            let runtime = supportRoot.appendingPathComponent("RKBX Link UI", isDirectory: true)
            let legacyRuntime = supportRoot.appendingPathComponent("Rkbx Link", isDirectory: true)
            do {
                if !fm.fileExists(atPath: runtime.path), fm.fileExists(atPath: legacyRuntime.path) {
                    try fm.copyItem(at: legacyRuntime, to: runtime)
                }
                try fm.createDirectory(at: runtime, withIntermediateDirectories: true)
                for relativePath in ["rkbx-link-ui", "config", "data/offsets-macos"] {
                    let source = packagedEngine.appendingPathComponent(relativePath)
                    let destination = runtime.appendingPathComponent(relativePath)
                    try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
                    if relativePath == "rkbx-link-ui" && fm.fileExists(atPath: destination.path) {
                        try fm.removeItem(at: destination)
                    }
                    if relativePath == "rkbx-link-ui" || !fm.fileExists(atPath: destination.path) {
                        try fm.copyItem(at: source, to: destination)
                    }
                }
                return runtime
            } catch {
                NSLog("Unable to prepare RKBX Link UI runtime: %@", error.localizedDescription)
            }
        }
        return URL(fileURLWithPath: fm.currentDirectoryPath)
    }

    func loadConfig() {
        do {
            rawConfig = try String(contentsOf: configURL, encoding: .utf8)
            var section = "General"
            var parsed: [ConfigEntry] = []
            for line in rawConfig.components(separatedBy: .newlines) {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("# =="), trimmed.hasSuffix("==") {
                    section = trimmed
                        .replacingOccurrences(of: "# ==", with: "")
                        .replacingOccurrences(of: "==", with: "")
                        .trimmingCharacters(in: .whitespaces)
                } else if !trimmed.isEmpty && !trimmed.hasPrefix("#") {
                    let parts = trimmed.split(maxSplits: 1, whereSeparator: { $0.isWhitespace })
                    let key = String(parts[0])
                    let value = parts.count > 1 ? String(parts[1]).trimmingCharacters(in: .whitespaces) : ""
                    parsed.append(ConfigEntry(id: key, key: key, value: value, section: section))
                }
            }
            configEntries = parsed
            configError = nil
            loadNetworkConfiguration()
        } catch {
            configError = "Unable to read \(configURL.path): \(error.localizedDescription)"
        }
    }

    func refreshLocalNetworkAddresses() {
        var addresses = [LocalNetworkAddress(interfaceName: "Loopback", address: "127.0.0.1")]
        var interfaces: UnsafeMutablePointer<ifaddrs>?
        if getifaddrs(&interfaces) == 0, let first = interfaces {
            defer { freeifaddrs(interfaces) }
            for pointer in sequence(first: first, next: { $0.pointee.ifa_next }) {
                let interface = pointer.pointee
                guard let socketAddress = interface.ifa_addr,
                      socketAddress.pointee.sa_family == UInt8(AF_INET) else { continue }
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                let result = getnameinfo(
                    socketAddress,
                    socklen_t(socketAddress.pointee.sa_len),
                    &host,
                    socklen_t(host.count),
                    nil,
                    0,
                    NI_NUMERICHOST
                )
                guard result == 0 else { continue }
                let address = String(cString: host)
                guard address != "127.0.0.1", address != "0.0.0.0" else { continue }
                let name = String(cString: interface.ifa_name)
                addresses.append(LocalNetworkAddress(interfaceName: name, address: address))
            }
        }
        localNetworkAddresses = Array(Dictionary(addresses.map { ($0.address, $0) }, uniquingKeysWith: { first, _ in first }).values).sorted {
            if $0.address == "127.0.0.1" { return true }
            if $1.address == "127.0.0.1" { return false }
            return ($0.interfaceName, $0.address) < ($1.interfaceName, $1.address)
        }
        if selectedOSCSourceAddress.isEmpty {
            selectedOSCSourceAddress = localNetworkAddresses.first?.address ?? "127.0.0.1"
        }
    }

    func loadNetworkConfiguration() {
        guard !configEntries.isEmpty else { return }
        if let source = configEntries.first(where: { $0.key == "osc.source" })?.value,
           let parsed = Self.splitSocketAddress(source) {
            selectedOSCSourceAddress = parsed.address
            oscSourcePort = parsed.port
        }
        if let destinations = configEntries.first(where: { $0.key == "osc.destination" })?.value {
            oscDestinations = destinations.split(separator: ",").compactMap {
                guard let parsed = Self.splitSocketAddress(String($0).trimmingCharacters(in: .whitespaces)) else { return nil }
                return OSCDestinationDraft(address: parsed.address, port: parsed.port)
            }
        }
        if oscDestinations.isEmpty {
            oscDestinations = [OSCDestinationDraft(address: "127.0.0.1", port: "4460")]
        }
        rememberSavedNetworkConfiguration()
    }

    func addOSCDestination() {
        oscDestinations.append(OSCDestinationDraft(address: "127.0.0.1", port: "4460"))
    }

    func removeOSCDestination(id: UUID) {
        guard oscDestinations.count > 1 else { return }
        oscDestinations.removeAll { $0.id == id }
    }

    func saveNetworkConfiguration() {
        networkConfigurationMessage = nil
        guard Self.validIPv4(selectedOSCSourceAddress) else {
            networkConfigurationMessage = "Select a local source address."
            return
        }
        guard Self.validPort(oscSourcePort) else {
            networkConfigurationMessage = "The source port must be between 1 and 65535."
            return
        }
        guard !oscDestinations.isEmpty,
              oscDestinations.allSatisfy({ Self.validIPv4($0.address) && Self.validPort($0.port) }) else {
            networkConfigurationMessage = "Every destination needs a valid IPv4 address and port."
            return
        }
        upsertConfigValue("\(selectedOSCSourceAddress):\(oscSourcePort)", key: "osc.source", section: "Open Sound Control")
        let destinationValue = oscDestinations
            .map { "\($0.address):\($0.port)" }
            .joined(separator: ",")
        upsertConfigValue(destinationValue, key: "osc.destination", section: "Open Sound Control")
        saveConfig()
        if configError == nil {
            rememberSavedNetworkConfiguration()
            networkConfigurationMessage = "Network configuration saved to \(configURL.path)."
        }
    }

    private func rememberSavedNetworkConfiguration() {
        savedNetworkSourceAddress = selectedOSCSourceAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        savedNetworkSourcePort = oscSourcePort.trimmingCharacters(in: .whitespacesAndNewlines)
        savedNetworkDestinations = normalizedNetworkDestinations
    }

    private func upsertConfigValue(_ value: String, key: String, section: String) {
        if let index = configEntries.firstIndex(where: { $0.key == key }) {
            configEntries[index].value = value
        } else {
            configEntries.append(ConfigEntry(id: key, key: key, value: value, section: section))
        }
    }

    private static func splitSocketAddress(_ value: String) -> (address: String, port: String)? {
        guard let separator = value.lastIndex(of: ":") else { return nil }
        let address = String(value[..<separator])
        let port = String(value[value.index(after: separator)...])
        guard !address.isEmpty, validPort(port) else { return nil }
        return (address, port)
    }

    private static func validPort(_ value: String) -> Bool {
        guard let port = Int(value) else { return false }
        return (1...65535).contains(port)
    }

    private static func validIPv4(_ value: String) -> Bool {
        var address = in_addr()
        return value.withCString { inet_pton(AF_INET, $0, &address) } == 1
    }

    func saveConfig() {
        var values = Dictionary(uniqueKeysWithValues: configEntries.map { ($0.key, $0.value) })
        var output: [String] = []
        for line in rawConfig.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, !trimmed.hasPrefix("#") else {
                output.append(line)
                continue
            }
            let parts = trimmed.split(maxSplits: 1, whereSeparator: { $0.isWhitespace })
            let key = String(parts[0])
            if let value = values.removeValue(forKey: key) {
                output.append(value.isEmpty ? key : "\(key) \(value)")
            } else {
                output.append(line)
            }
        }
        for entry in configEntries where values[entry.key] != nil {
            output.append(entry.value.isEmpty ? entry.key : "\(entry.key) \(entry.value)")
            values.removeValue(forKey: entry.key)
        }
        do {
            rawConfig = output.joined(separator: "\n")
            try rawConfig.write(to: configURL, atomically: true, encoding: .utf8)
            configError = nil
            appendLog("[Interface] Configuration saved")
        } catch {
            configError = "Unable to save: \(error.localizedDescription)"
        }
    }

    func binding(for id: String) -> Binding<String> {
        Binding(
            get: { self.configEntries.first(where: { $0.id == id })?.value ?? "" },
            set: { value in
                guard let index = self.configEntries.firstIndex(where: { $0.id == id }) else { return }
                self.configEntries[index].value = value
            }
        )
    }

    func boolBinding(for id: String) -> Binding<Bool> {
        Binding(
            get: { self.configEntries.first(where: { $0.id == id })?.value == "true" },
            set: { self.setValue($0 ? "true" : "false", for: id) }
        )
    }

    private func setValue(_ value: String, for id: String) {
        guard let index = configEntries.firstIndex(where: { $0.id == id }) else { return }
        configEntries[index].value = value
    }

    func start() {
        guard !isRunning else { return }
        // The Overview already keeps this status current. Running the full
        // codesign/task-access probe here blocks AppKit long enough to show
        // the macOS busy cursor before the engine process starts.
        if rekordboxVersion != nil && !isRekordboxVersionSupported {
            status = "Unsupported Rekordbox version"
            appendLog("[Interface] No memory offsets are available for Rekordbox \(rekordboxVersion ?? "unknown")")
            return
        }
        saveConfig()
        let executable = engineURL
        guard FileManager.default.isExecutableFile(atPath: executable.path) else {
            status = "Engine not found"
            appendLog("[Interface] Build the engine first with: cargo build --release")
            return
        }

        let task = Process()
        let pipe = Pipe()
        task.executableURL = executable
        task.currentDirectoryURL = projectDirectory
        task.standardOutput = pipe
        task.standardError = pipe
        var environment = ProcessInfo.processInfo.environment
        environment["RKBX_GUI_EVENTS"] = "1"
        task.environment = environment
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }
            Task { @MainActor in self?.consume(text) }
        }
        task.terminationHandler = { [weak self] task in
            Task { @MainActor in
                self?.isRunning = false
                self?.status = "Stopped (code \(task.terminationStatus))"
                pipe.fileHandleForReading.readabilityHandler = nil
            }
        }
        do {
            try task.run()
            process = task
            isRunning = true
            status = "Running"
            appendLog("[Interface] Engine started")
        } catch {
            status = "Failed to start"
            appendLog("[Interface] \(error.localizedDescription)")
        }
    }

    func stop() {
        guard let process, process.isRunning else { return }
        process.terminate()
        status = "Stopping…"
    }

    func clearLogs() { logs.removeAll(keepingCapacity: true) }
    func clearOSC() { oscEvents.removeAll(keepingCapacity: true) }

    func launchRekordbox() {
        guard let rekordboxPath else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        NSWorkspace.shared.openApplication(
            at: URL(fileURLWithPath: rekordboxPath),
            configuration: configuration
        ) { [weak self] _, error in
            Task { @MainActor in
                if let error {
                    self?.scannerMessage = "Unable to launch Rekordbox: \(error.localizedDescription)"
                } else {
                    self?.scannerMessage = "Rekordbox launched. Load a track, then click Refresh."
                }
            }
        }
    }

    func resetCalibration() {
        stopPointerMonitor()
        deck1CandidateAddresses.removeAll()
        deck2CandidateAddresses.removeAll()
        deck1InitialAddresses.removeAll()
        deck2InitialAddresses.removeAll()
        deck1InitialCaptured = false
        deck2InitialCaptured = false
        deck1Verified = false
        deck2Verified = false
        deck1BPMFiltered = false
        deck2BPMFiltered = false
        deck1CandidateCount = 0
        deck2CandidateCount = 0
        deck1InitialCandidateCount = 0
        deck2InitialCandidateCount = 0
        deck1ConfirmedAddress = ""
        deck2ConfirmedAddress = ""
        deck1ConfirmedValue = ""
        deck2ConfirmedValue = ""
        stableRootOffset = ""
        deck1TrackPreview = ""
        deck2TrackPreview = ""
        canRetryBroadPointerSearch = false
        deck1PointerPaths = []
        deck2PointerPaths = []
        pointerScanProgress = ""
        pointerPathsNeedRestartValidation = false
        rustPointerListPath = ""
        rustPointerPathCount = 0
        rustPointerTestedCount = 0
        rustPointerRescanCount = 0
        rustBestPointerPath = ""
        rustStablePointerPath = ""
        rustPreferredPathRepeated = false
        rustLivePointerValue = ""
        rustLivePointerAddress = ""
        configuredMasterBPMValue = ""
        configuredMasterBPMAddress = ""
        configuredMasterDeck = ""
        discoveredPathMatchesConfiguration = false
        diagnosticAgreementValueCount = 0
        diagnosticAgreementValues.removeAll()
        knownLayoutResults = []
        isInspectingKnownLayout = false
        knownANLZBeatgridCount = 0
        knownANLZPhraseCount = 0
        blindDeckBPMCandidates = Array(repeating: [], count: 4)
        blindDeckBPMCaptured = Array(repeating: false, count: 4)
        blindDeckPositionMoving = Array(repeating: false, count: 4)
        blindDeckPositionPaused = Array(repeating: false, count: 4)
        commonDeckRoots = []
        selectedCommonDeckRoot = ""
        selectedCommonDeckPath = ""
        commonDeckRootValidationCount = 0
        commonDeckLiveValues = Array(repeating: "", count: 4)
        deckStructurePointerListPath = ""
        deckStructurePointerPathCount = 0
        deckStructurePointerRescanCount = 0
        masterIndexSnapshotPath = ""
        masterIndexCandidatePath = ""
        masterIndexCandidateCount = 0
        masterIndexAddress = ""
        masterIndexPointerListPath = ""
        masterIndexPointerPathCount = 0
        masterIndexPointerRescanCount = 0
        relativeMasterIndexConfirmations = []
        relativeMasterIndexPath = ""
        masterIndexStablePointerPath = ""
        trackInfoAddressListPath = ""
        trackInfoCandidateCount = 0
        trackInfoPointerListPath = ""
        trackInfoPointerPathCount = 0
        trackInfoPointerRescanCount = 0
        trackInfoStablePointerPath = ""
        trackInfoFourDecksValidated = false
        anlzAddressListPath = ""
        anlzCandidateCount = 0
        anlzPointerListPath = ""
        anlzPointerSnapshotPath = ""
        anlzPointerPathCount = 0
        anlzPointerRescanCount = 0
        anlzStablePointerPath = ""
        anlzFourDecksValidated = false
        validatedMasterBPMPath = ""
        validatedMasterBPMAddress = ""
        validatedMasterBPMValue = ""
        templateSourceVersion = ""
        templateFields = []
        confirmedTemplateFieldIDs = []
        generatedOffsetsEntry = ""
        isValidatingTemplate = false
        rustConfirmedLiveValueCount = 0
        confirmedLivePointerValues.removeAll()
        lastLivePointerPath = ""
        UserDefaults.standard.removeObject(forKey: "rustScanner.pointerListPath")
        UserDefaults.standard.removeObject(forKey: "rustScanner.rescanCount")
        UserDefaults.standard.removeObject(forKey: "rustScanner.bestPath")
        UserDefaults.standard.removeObject(forKey: "rustScanner.stablePath")
        scannerResults = []
        scannerMessage = "Calibration reset. Enter the two BPM values currently displayed in Rekordbox."
        try? FileManager.default.removeItem(at: calibrationStateURL)
    }

    func scanMemory(for valueText: String, toleranceText: String, deck: Int, verification: Bool) {
        guard !isScanningMemory else { return }
        guard Float(valueText.replacingOccurrences(of: ",", with: ".")) != nil else {
            scannerMessage = "Enter a valid numeric value, for example 120.0."
            return
        }
        let normalizedValue = valueText.replacingOccurrences(of: ",", with: ".")
        // Rekordbox displays a rounded BPM while memory contains the underlying
        // Float32. A minimum ±0.01 margin covers two-decimal display rounding;
        // the second capture removes the additional false positives.
        let requestedTolerance = Float(toleranceText.replacingOccurrences(of: ",", with: ".")) ?? 0.01
        let normalizedTolerance = String(max(abs(requestedTolerance), 0.01))
        let executable = engineURL
        guard FileManager.default.isExecutableFile(atPath: executable.path) else {
            scannerMessage = "The memory scanner engine is unavailable."
            return
        }

        let task = Process()
        let pipe = Pipe()
        task.executableURL = executable
        task.currentDirectoryURL = projectDirectory
        let previousCandidates = deck == 1 ? deck1CandidateAddresses : deck2CandidateAddresses
        if verification {
            guard !previousCandidates.isEmpty else {
                scannerMessage = "Deck \(deck) has no initial candidates. Repeat the initial BPM capture first."
                return
            }
            task.arguments = ["--check-f32-addresses", normalizedValue, normalizedTolerance]
                + previousCandidates.sorted()
        } else {
            task.arguments = ["--scan-f32", normalizedValue, normalizedTolerance, "all"]
        }
        task.standardOutput = pipe
        task.standardError = pipe
        task.terminationHandler = { [weak self] task in
            let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            Task { @MainActor in
                self?.isScanningMemory = false
                let lines = output.components(separatedBy: .newlines).filter { !$0.isEmpty }
                let matches = lines.filter { $0.hasPrefix("RKBX_MATCH\t") }
                let addresses = Set(matches.compactMap { line in
                    let fields = line.components(separatedBy: "\t")
                    return fields.count > 1 ? fields[1] : nil
                })
                var candidates = addresses
                if deck == 1 {
                    if verification {
                        candidates.formIntersection(previousCandidates)
                    } else {
                        self?.deck1InitialAddresses = candidates
                        self?.deck1InitialCandidateCount = candidates.count
                    }
                    if !candidates.isEmpty || !verification {
                        self?.deck1CandidateAddresses = candidates
                        self?.deck1CandidateCount = candidates.count
                    }
                    if !verification { self?.deck1InitialCaptured = true }
                    self?.deck1BPMFiltered = verification && !candidates.isEmpty
                    if verification && !candidates.isEmpty { self?.deck1LastBPM = normalizedValue }
                    self?.deck1Verified = verification && candidates.count == 1
                    if verification, candidates.count == 1,
                       let line = matches.first(where: {
                           let fields = $0.components(separatedBy: "\t")
                           return fields.count > 1 && candidates.contains(fields[1])
                       }) {
                        let fields = line.components(separatedBy: "\t")
                        self?.deck1ConfirmedAddress = fields.count > 1 ? fields[1] : ""
                        self?.deck1ConfirmedValue = fields.last ?? ""
                    }
                } else {
                    if verification {
                        candidates.formIntersection(previousCandidates)
                    } else {
                        self?.deck2InitialAddresses = candidates
                        self?.deck2InitialCandidateCount = candidates.count
                    }
                    if !candidates.isEmpty || !verification {
                        self?.deck2CandidateAddresses = candidates
                        self?.deck2CandidateCount = candidates.count
                    }
                    if !verification { self?.deck2InitialCaptured = true }
                    self?.deck2BPMFiltered = verification && !candidates.isEmpty
                    if verification && !candidates.isEmpty { self?.deck2LastBPM = normalizedValue }
                    self?.deck2Verified = verification && candidates.count == 1
                    if verification, candidates.count == 1,
                       let line = matches.first(where: {
                           let fields = $0.components(separatedBy: "\t")
                           return fields.count > 1 && candidates.contains(fields[1])
                       }) {
                        let fields = line.components(separatedBy: "\t")
                        self?.deck2ConfirmedAddress = fields.count > 1 ? fields[1] : ""
                        self?.deck2ConfirmedValue = fields.last ?? ""
                    }
                }
                self?.scannerResults = matches.filter { line in
                    let fields = line.components(separatedBy: "\t")
                    return fields.count > 1 && candidates.contains(fields[1])
                }
                if task.terminationStatus == 0 {
                    let phase = verification ? "verification" : "initial capture"
                    self?.scannerMessage = candidates.isEmpty
                        ? "Deck \(deck) \(phase) matched none of the previous candidates. They were preserved; correct the BPM and retry."
                        : candidates.count == 1
                            ? "Deck \(deck) confirmed: one persistent address remains."
                            : "Deck \(deck) \(phase) complete: \(candidates.count) candidates remain. Change the pitch again and verify once more."
                } else {
                    self?.scannerMessage = output.isEmpty ? "The memory scan failed." : output
                }
                self?.saveCalibrationState()
            }
        }
        do {
            try task.run()
            isScanningMemory = true
            scannerResults = []
            scannerMessage = "Scanning Deck \(deck) for BPM \(normalizedValue)…"
        } catch {
            scannerMessage = "Unable to start the scanner: \(error.localizedDescription)"
        }
    }

    private var pointerListsDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("RKBX Link UI", isDirectory: true)
            .appendingPathComponent("Pointer Lists", isDirectory: true)
    }

    func scanCompleteMasterPointerList() {
        let candidates = deck1CandidateAddresses.sorted()
        guard !isScanningMemory, !candidates.isEmpty else {
            scannerMessage = "Retain at least one master-tempo address before starting the pointer scan."
            return
        }
        do {
            try FileManager.default.createDirectory(at: pointerListsDirectory, withIntermediateDirectories: true)
        } catch {
            scannerMessage = "Unable to create the pointer-list directory: \(error.localizedDescription)"
            return
        }
        let version = (rekordboxVersion ?? "unknown").replacingOccurrences(of: ".", with: "-")
        let outputURL = pointerListsDirectory.appendingPathComponent("rekordbox-\(version)-master.ptr")
        runPointerFileOperation(
            arguments: ["--pointer-scan-file"] + candidates + [outputURL.path],
            initialMessage: "Scanning every readable pointer path for \(candidates.count) retained master-tempo candidate(s). The complete list is being written to disk…"
        ) { [weak self] output in
            guard let self else { return }
            guard let summary = output.components(separatedBy: .newlines)
                .last(where: { $0.hasPrefix("RKBX_POINTER_COMPLETE\t") }) else {
                self.scannerMessage = output.isEmpty ? "The pointer scan did not produce a complete list." : output
                return
            }
            self.rustPointerListPath = outputURL.path
            self.rustPointerPathCount = Self.integerField("paths", in: summary) ?? 0
            self.rustPointerTestedCount = 0
            self.rustPointerRescanCount = 0
            self.rustBestPointerPath = ""
            self.rustStablePointerPath = ""
            UserDefaults.standard.set(outputURL.path, forKey: "rustScanner.pointerListPath")
            UserDefaults.standard.set(0, forKey: "rustScanner.rescanCount")
            UserDefaults.standard.removeObject(forKey: "rustScanner.bestPath")
            UserDefaults.standard.removeObject(forKey: "rustScanner.stablePath")
            self.scannerMessage = "Complete pointer list saved: \(self.rustPointerPathCount) path(s). Restart Rekordbox before the first Float-value rescan."
        }
    }

    func scanCompleteDeckStructurePointerList() {
        let candidates = blindDeckBPMCandidates[0]
        guard !isScanningMemory, !candidates.isEmpty else {
            scannerMessage = "Retain at least one Deck 1 BPM address before creating its pointer list."
            return
        }
        do { try FileManager.default.createDirectory(at: pointerListsDirectory, withIntermediateDirectories: true) }
        catch { scannerMessage = "Unable to create the pointer-list directory: \(error.localizedDescription)"; return }
        let version = (rekordboxVersion ?? "unknown").replacingOccurrences(of: ".", with: "-")
        let outputURL = pointerListsDirectory.appendingPathComponent("rekordbox-\(version)-deck-structure.ptr")
        runPointerFileOperation(
            arguments: ["--pointer-scan-file"] + candidates + [outputURL.path],
            initialMessage: "Scanning the complete pointer list for \(candidates.count) retained Deck 1 BPM address(es)…"
        ) { [weak self] output in
            guard let self, let summary = output.components(separatedBy: .newlines).last(where: { $0.hasPrefix("RKBX_POINTER_COMPLETE\t") }) else { return }
            self.deckStructurePointerListPath = outputURL.path
            self.deckStructurePointerPathCount = Self.integerField("paths", in: summary) ?? 0
            self.deckStructurePointerRescanCount = 0
            self.commonDeckRoots = []
            self.selectedCommonDeckRoot = ""
            self.selectedCommonDeckPath = ""
            self.commonDeckRootValidationCount = 0
            self.scannerMessage = "Complete Deck 1 pointer list saved with \(self.deckStructurePointerPathCount) path(s). Restart Rekordbox before rescanning it."
            self.saveCalibrationState()
        }
    }

    func rescanDeckStructurePointerList(deck1BPM: String, toleranceText: String) {
        guard !isScanningMemory, !deckStructurePointerListPath.isEmpty else {
            scannerMessage = "Create the complete Deck 1 pointer list first."
            return
        }
        let value = deck1BPM.replacingOccurrences(of: ",", with: ".")
        guard Float(value) != nil else { scannerMessage = "Enter the current Deck 1 BPM."; return }
        let tolerance = String(max(abs(Float(toleranceText.replacingOccurrences(of: ",", with: ".")) ?? 0.01), 0.01))
        let inputURL = URL(fileURLWithPath: deckStructurePointerListPath)
        let outputURL = inputURL.deletingLastPathComponent().appendingPathComponent("deck-structure-rescan-\(deckStructurePointerRescanCount + 1).ptr")
        runPointerFileOperation(
            arguments: ["--rescan-pointer-file", inputURL.path, outputURL.path, value, tolerance],
            initialMessage: "Rescanning the complete Deck 1 pointer list for BPM \(value)…"
        ) { [weak self] output in
            guard let self, let summary = output.components(separatedBy: .newlines).last(where: { $0.hasPrefix("RKBX_RESCAN_COMPLETE\t") }) else { return }
            self.deckStructurePointerListPath = outputURL.path
            self.deckStructurePointerPathCount = Self.integerField("valid", in: summary) ?? 0
            self.deckStructurePointerRescanCount += 1
            self.commonDeckRoots = []
            self.selectedCommonDeckRoot = ""
            self.selectedCommonDeckPath = ""
            self.commonDeckRootValidationCount = 0
            self.scannerMessage = "Deck structure rescan \(self.deckStructurePointerRescanCount) retained \(self.deckStructurePointerPathCount) complete path(s)."
            self.saveCalibrationState()
        }
    }

    func analyzeCommonDeckPaths(bpmTexts: [String], toleranceText: String) {
        guard !isScanningMemory, !deckStructurePointerListPath.isEmpty, bpmTexts.count == 4 else { return }
        let values = bpmTexts.map { $0.replacingOccurrences(of: ",", with: ".") }
        guard values.allSatisfy({ Float($0) != nil }) else { scannerMessage = "Enter four valid deck BPM values."; return }
        let tolerance = String(max(abs(Float(toleranceText.replacingOccurrences(of: ",", with: ".")) ?? 0.01), 0.01))
        let task = Process(); let pipe = Pipe()
        task.executableURL = engineURL; task.currentDirectoryURL = projectDirectory
        task.arguments = ["--find-common-deck-path", deckStructurePointerListPath] + values + [tolerance]
        task.standardOutput = pipe; task.standardError = pipe
        task.terminationHandler = { [weak self] task in
            let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            Task { @MainActor in
                guard let self else { return }; self.isScanningMemory = false
                guard task.terminationStatus == 0 else { self.scannerMessage = output.isEmpty ? "Common-path analysis failed." : output; return }
                let rows = output.components(separatedBy: .newlines).filter { $0.hasPrefix("RKBX_COMMON_PATH\t") }
                self.commonDeckRoots = rows
                self.selectedCommonDeckRoot = ""
                self.selectedCommonDeckPath = ""
                if rows.count == 1 {
                    let fields = rows[0].components(separatedBy: "\t")
                    self.selectedCommonDeckRoot = fields.count > 1 ? fields[1] : ""
                    self.selectedCommonDeckPath = rows[0]
                    let attributes = Dictionary(uniqueKeysWithValues: fields.dropFirst(2).compactMap { item -> (String, String)? in
                        let parts = item.split(separator: "=", maxSplits: 1).map(String.init); return parts.count == 2 ? (parts[0], parts[1]) : nil
                    })
                    for deck in 0..<4 { if let address = attributes["deck\(deck + 1)"] { self.blindDeckBPMCandidates[deck] = [address] } }
                }
                self.commonDeckRootValidationCount = rows.count == 1 ? min(self.deckStructurePointerRescanCount, 2) : 0
                self.scannerMessage = rows.count == 1
                    ? "One destination-equivalent structure survived the restart rescans. Its shortest pointer path was selected."
                    : "\(rows.count) distinct destination structures remain. Perform another restart rescan before selection."
                self.saveCalibrationState()
            }
        }
        do { try task.run(); isScanningMemory = true; scannerMessage = "Testing every surviving pointer path against all four deck BPM values…" }
        catch { scannerMessage = "Unable to analyze common deck paths: \(error.localizedDescription)" }
    }

    func captureMasterIndexDeck1() {
        guard !isScanningMemory else { return }
        do { try FileManager.default.createDirectory(at: pointerListsDirectory, withIntermediateDirectories: true) }
        catch { scannerMessage = "Unable to create the calibration directory: \(error.localizedDescription)"; return }
        let snapshot = pointerListsDirectory.appendingPathComponent("master-index-deck1.snapshot")
        runPointerFileOperation(arguments: ["--capture-u8-snapshot", snapshot.path], initialMessage: "Capturing all readable Rekordbox memory while Deck 1 is Master…") { [weak self] _ in
            guard let self else { return }
            self.masterIndexSnapshotPath = snapshot.path
            self.masterIndexCandidatePath = ""
            self.masterIndexCandidateCount = 0
            self.masterIndexAddress = ""
            self.relativeMasterIndexConfirmations = []
            self.relativeMasterIndexPath = ""
            self.scannerMessage = "Deck 1 Master state captured. Set Deck 2 as Master, then continue the exact 0 → 1 comparison."
            self.saveCalibrationState()
        }
    }

    func testRelativeMasterIndex(masterDeck: Int) {
        guard !isScanningMemory, (1...4).contains(masterDeck), let masterBPMRoot = preferredMasterBPMRoot() else {
            scannerMessage = "A live-validated Master BPM pointer path is required before testing the relative Master Index layout."
            return
        }
        let source = templateSourceVersion.isEmpty ? "7.2.18" : templateSourceVersion
        let offsets = projectDirectory.appendingPathComponent("data/offsets-macos")
        runPointerFileOperation(
            arguments: ["--test-relative-master-index", offsets.path, source, masterBPMRoot, String(masterDeck - 1)],
            initialMessage: "Testing the \(source) relative Master Index hypothesis while Deck \(masterDeck) is Master…"
        ) { [weak self] result in
            guard let self, let row = result.components(separatedBy: .newlines).last(where: { $0.hasPrefix("RKBX_RELATIVE_MASTER\t") }) else { return }
            let attributes = Dictionary(uniqueKeysWithValues: row.components(separatedBy: "\t").dropFirst().compactMap { item -> (String, String)? in
                let parts = item.split(separator: "=", maxSplits: 1).map(String.init); return parts.count == 2 ? (parts[0], parts[1]) : nil
            })
            guard attributes["match"] == "true", let address = attributes["address"], address != "unreadable" else { return }
            self.relativeMasterIndexConfirmations.insert(masterDeck)
            self.relativeMasterIndexPath = "\(attributes["root"] ?? "") \(attributes["path"] ?? "")"
            self.masterIndexAddress = address
            self.masterIndexCandidateCount = 1
            self.scannerMessage = self.relativeMasterIndexConfirmations.count == 4
                ? "The relative Master Index hypothesis followed all four exact values. Save its complete pointer list next."
                : "Deck \(masterDeck) matched. Confirm every other Master deck before accepting this hypothesis."
            self.saveCalibrationState()
        }
    }

    private func preferredMasterBPMRoot() -> String? {
        preferredMasterBPMPath()?.root
    }

    private func parsedPointerPath(_ text: String) -> (root: String, offsets: String)? {
        let fields = text.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty && $0 != "PATH" }
        guard let rootIndex = fields.firstIndex(where: { $0.hasPrefix("root+0x") }), rootIndex + 1 < fields.count else { return nil }
        return (fields[rootIndex], fields[(rootIndex + 1)...].joined(separator: " "))
    }

    private func preferredMasterBPMPath() -> (root: String, offsets: String)? {
        let direct = rustStablePointerPath.isEmpty ? rustBestPointerPath : rustStablePointerPath
        let directFields = direct.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty && $0 != "PATH" }
        if let rootIndex = directFields.firstIndex(where: { $0.hasPrefix("root+0x") }), rootIndex + 1 < directFields.count {
            return (directFields[rootIndex], directFields[(rootIndex + 1)...].joined(separator: " "))
        }
        guard !rustPointerListPath.isEmpty,
              let text = try? String(contentsOfFile: rustPointerListPath, encoding: .utf8) else { return nil }
        let candidates = text.components(separatedBy: .newlines).compactMap { line -> (Int, Int, String, String)? in
            let fields = line.components(separatedBy: "\t")
            guard fields.count == 3, fields[0] == "PATH", fields[1].hasPrefix("root+0x") else { return nil }
            let offsets = fields[2].split(separator: " ").compactMap { Int($0, radix: 16) }
            return offsets.isEmpty ? nil : (offsets.count, offsets.reduce(0, +), fields[1], fields[2])
        }
        guard let best = candidates.min(by: { ($0.0, $0.1) < ($1.0, $1.1) }) else { return nil }
        return (best.2, best.3)
    }

    func filterMasterIndex(masterDeck: Int) {
        guard !isScanningMemory, (1...4).contains(masterDeck) else { return }
        let output = pointerListsDirectory.appendingPathComponent("master-index-deck\(masterDeck).candidates")
        let arguments: [String]
        if masterDeck == 2 && masterIndexCandidatePath.isEmpty {
            guard !masterIndexSnapshotPath.isEmpty else { scannerMessage = "Capture Deck 1 as Master first."; return }
            arguments = ["--filter-u8-transition", masterIndexSnapshotPath, "0", "1", output.path]
        } else {
            guard !masterIndexCandidatePath.isEmpty else { scannerMessage = "Complete the preceding Master deck comparison first."; return }
            arguments = ["--filter-u8-addresses", masterIndexCandidatePath, String(masterDeck - 1), output.path]
        }
        runPointerFileOperation(arguments: arguments, initialMessage: "Filtering every candidate while Deck \(masterDeck) is Master…") { [weak self] result in
            guard let self, let summary = result.components(separatedBy: .newlines).last(where: { $0.hasPrefix("RKBX_U8_FILTER\t") }) else { return }
            self.masterIndexCandidatePath = output.path
            self.masterIndexCandidateCount = Self.integerField("count", in: summary) ?? 0
            let address = summary.split(separator: "\t").first(where: { $0.hasPrefix("address=") }).map { String($0.dropFirst(8)) } ?? ""
            self.masterIndexAddress = self.masterIndexCandidateCount == 1 ? address : ""
            self.scannerMessage = self.masterIndexCandidateCount == 1
                ? "One Master Deck Index address remains: \(address). A pointer scan and restart validation are still required."
                : "Deck \(masterDeck) filtering retained \(self.masterIndexCandidateCount) Master Deck Index candidate(s)."
            self.saveCalibrationState()
            if masterDeck == 4, self.masterIndexCandidateCount > 0 {
                self.scanMasterIndexPointerList()
            }
        }
    }

    func scanMasterIndexPointerList() {
        var addresses: [String] = []
        if !masterIndexCandidatePath.isEmpty, let text = try? String(contentsOfFile: masterIndexCandidatePath, encoding: .utf8) {
            addresses = text.components(separatedBy: .newlines).filter { $0.hasPrefix("0x") }
        }
        if addresses.isEmpty, !masterIndexAddress.isEmpty { addresses = [masterIndexAddress] }
        guard !addresses.isEmpty else { scannerMessage = "Retain at least one behaviorally confirmed Master Deck Index address first."; return }
        let output = pointerListsDirectory.appendingPathComponent("master-index.ptr")
        runPointerFileOperation(arguments: ["--pointer-scan-file"] + addresses + [output.path], initialMessage: "Scanning the complete pointer list for all \(addresses.count) synchronized Master Deck Index address(es)…") { [weak self] result in
            guard let self, let summary = result.components(separatedBy: .newlines).last(where: { $0.hasPrefix("RKBX_POINTER_COMPLETE\t") }) else { return }
            self.masterIndexPointerListPath = output.path
            self.masterIndexPointerPathCount = Self.integerField("paths", in: summary) ?? 0
            self.masterIndexPointerRescanCount = 0
            self.masterIndexStablePointerPath = ""
            self.scannerMessage = "Complete Master Deck Index pointer list saved. Restart Rekordbox, select any Master deck and rescan with its index."
            self.saveCalibrationState()
        }
    }

    func rescanMasterIndexPointerList(masterDeck: Int) {
        guard !masterIndexPointerListPath.isEmpty, (1...4).contains(masterDeck) else { return }
        let input = URL(fileURLWithPath: masterIndexPointerListPath)
        let output = input.deletingLastPathComponent().appendingPathComponent("master-index-rescan-\(masterIndexPointerRescanCount + 1).ptr")
        runPointerFileOperation(arguments: ["--rescan-u8-pointer-file", input.path, output.path, String(masterDeck - 1)], initialMessage: "Rescanning every Master Deck Index pointer path for Deck \(masterDeck)…") { [weak self] result in
            guard let self, let summary = result.components(separatedBy: .newlines).last(where: { $0.hasPrefix("RKBX_U8_RESCAN_COMPLETE\t") }) else { return }
            self.masterIndexPointerListPath = output.path
            self.masterIndexPointerPathCount = Self.integerField("valid", in: summary) ?? 0
            self.masterIndexPointerRescanCount += 1
            if let best = result.components(separatedBy: .newlines).last(where: { $0.hasPrefix("RKBX_U8_BEST_PATH\t") }) {
                let path = best.replacingOccurrences(of: "RKBX_U8_BEST_PATH\tPATH\t", with: "")
                if self.masterIndexPointerRescanCount >= 1 {
                    let pathChanged = self.masterIndexStablePointerPath != path
                    self.masterIndexStablePointerPath = path
                    if pathChanged {
                        self.replaceMasterIndexTemplateWithPendingPath(path)
                    }
                }
            }
            self.scannerMessage = "Master Deck Index rescan \(self.masterIndexPointerRescanCount) retained \(self.masterIndexPointerPathCount) complete path(s)."
            self.saveCalibrationState()
        }
    }

    private func replaceMasterIndexTemplateWithPendingPath(_ path: String) {
        guard let parsed = parsedPointerPath(path) else { return }
        let normalizedPath = "\(parsed.root.replacingOccurrences(of: "root+0x", with: "")) \(parsed.offsets)"
        templateFields.removeAll { $0.field == "master_index" && $0.deck == 0 }
        templateFields.append(OffsetTemplateField(
            field: "master_index",
            deck: 0,
            path: normalizedPath,
            address: "",
            value: "Pending live refresh",
            candidate: false
        ))
        confirmedTemplateFieldIDs.remove("master_index-0")
        generatedOffsetsEntry = ""
    }

    func rescanMasterPointerList(valueText: String, toleranceText: String) {
        stopPointerMonitor()
        guard !isScanningMemory, !rustPointerListPath.isEmpty else {
            scannerMessage = "Create or restore a complete pointer list before rescanning."
            return
        }
        let value = valueText.replacingOccurrences(of: ",", with: ".")
        guard Float(value) != nil else {
            scannerMessage = "Enter the master BPM currently displayed by Rekordbox."
            return
        }
        let tolerance = String(max(abs(Float(toleranceText.replacingOccurrences(of: ",", with: ".")) ?? 0.01), 0.01))
        let inputURL = URL(fileURLWithPath: rustPointerListPath)
        let outputURL = inputURL.deletingLastPathComponent()
            .appendingPathComponent("master-rescan-\(rustPointerRescanCount + 1).ptr")
        runPointerFileOperation(
            arguments: ["--rescan-pointer-file", inputURL.path, outputURL.path, value, tolerance],
            initialMessage: "Rescanning the complete on-disk pointer list for Float value \(value)…"
        ) { [weak self] output in
            guard let self else { return }
            guard let summary = output.components(separatedBy: .newlines)
                .last(where: { $0.hasPrefix("RKBX_RESCAN_COMPLETE\t") }) else {
                self.scannerMessage = output.isEmpty ? "The pointer-list rescan did not complete." : output
                return
            }
            self.rustPointerListPath = outputURL.path
            self.rustPointerPathCount = Self.integerField("valid", in: summary) ?? 0
            self.rustPointerTestedCount = Self.integerField("tested", in: summary) ?? 0
            self.rustPointerRescanCount += 1
            let previousBest = self.rustBestPointerPath
            if let best = output.components(separatedBy: .newlines)
                .last(where: { $0.hasPrefix("RKBX_BEST_PATH\tPATH\t") }) {
                self.rustBestPointerPath = String(best.dropFirst("RKBX_BEST_PATH\tPATH\t".count))
            } else {
                self.rustBestPointerPath = ""
            }
            self.rustPreferredPathRepeated = !previousBest.isEmpty && previousBest == self.rustBestPointerPath
            self.rustStablePointerPath = ""
            self.rustLivePointerValue = ""
            self.rustLivePointerAddress = ""
            self.configuredMasterBPMValue = ""
            self.configuredMasterBPMAddress = ""
            self.configuredMasterDeck = ""
            self.discoveredPathMatchesConfiguration = false
            self.diagnosticAgreementValueCount = 0
            self.diagnosticAgreementValues.removeAll()
            self.rustConfirmedLiveValueCount = 0
            self.confirmedLivePointerValues.removeAll()
            self.lastLivePointerPath = ""
            UserDefaults.standard.set(outputURL.path, forKey: "rustScanner.pointerListPath")
            UserDefaults.standard.set(self.rustPointerRescanCount, forKey: "rustScanner.rescanCount")
            UserDefaults.standard.set(self.rustBestPointerPath, forKey: "rustScanner.bestPath")
            UserDefaults.standard.removeObject(forKey: "rustScanner.stablePath")
            self.scannerMessage = "Rescan \(self.rustPointerRescanCount) complete: \(self.rustPointerPathCount) of \(Self.integerField("tested", in: summary) ?? 0) path(s) survived."
        }
    }

    func startPointerMonitor() {
        guard !isMonitoringPointer, !rustPointerListPath.isEmpty, !rustBestPointerPath.isEmpty else {
            scannerMessage = "Complete at least one pointer-list rescan before starting live monitoring."
            return
        }
        let task = Process()
        let pipe = Pipe()
        task.executableURL = engineURL
        task.currentDirectoryURL = projectDirectory
        let offsetsURL = projectDirectory.appendingPathComponent("data/offsets-macos")
        var monitorArguments = ["--monitor-best-pointer-path", rustPointerListPath, "200"]
        if let version = rekordboxVersion, FileManager.default.fileExists(atPath: offsetsURL.path) {
            monitorArguments += [offsetsURL.path, version]
        }
        task.arguments = monitorArguments
        task.standardOutput = pipe
        task.standardError = pipe
        pointerMonitorRemainder = ""
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }
            let chunk = String(decoding: data, as: UTF8.self)
            Task { @MainActor in self?.consumePointerMonitorOutput(chunk) }
        }
        task.terminationHandler = { [weak self] task in
            pipe.fileHandleForReading.readabilityHandler = nil
            Task { @MainActor in
                self?.isMonitoringPointer = false
                self?.pointerMonitorProcess = nil
                if task.terminationStatus != 0 && !(self?.pointerMonitorRemainder.isEmpty ?? true) {
                    self?.scannerMessage = self?.pointerMonitorRemainder ?? "The live pointer monitor stopped."
                }
            }
        }
        do {
            try task.run()
            pointerMonitorProcess = task
            isMonitoringPointer = true
            scannerMessage = "Live pointer monitoring started. Move the Rekordbox pitch control and compare both BPM displays."
        } catch {
            scannerMessage = "Unable to start live pointer monitoring: \(error.localizedDescription)"
        }
    }

    func stopPointerMonitor() {
        guard let pointerMonitorProcess, pointerMonitorProcess.isRunning else { return }
        pointerMonitorProcess.terminate()
        isMonitoringPointer = false
    }

    func confirmLivePointerValueMatchesRekordbox() {
        guard !rustLivePointerValue.isEmpty, !rustBestPointerPath.isEmpty else { return }
        if !lastLivePointerPath.isEmpty && lastLivePointerPath != rustBestPointerPath {
            confirmedLivePointerValues.removeAll()
        }
        lastLivePointerPath = rustBestPointerPath
        let displayedValue = Float(rustLivePointerValue)
            .map { String(format: "%.2f", $0) } ?? rustLivePointerValue
        confirmedLivePointerValues.insert(displayedValue)
        rustConfirmedLiveValueCount = confirmedLivePointerValues.count
        if rustConfirmedLiveValueCount >= 2 && rustPointerRescanCount >= 2 {
            rustStablePointerPath = rustBestPointerPath
            UserDefaults.standard.set(rustStablePointerPath, forKey: "rustScanner.stablePath")
            scannerMessage = "Live validation complete: the same pointer path matched two distinct BPM values observed directly from memory."
        } else if rustConfirmedLiveValueCount >= 2 {
            scannerMessage = "Live BPM behavior is confirmed, but the path has survived only \(rustPointerRescanCount) restart rescan(s). Restart Rekordbox and complete at least one more full-list rescan before approval."
        } else {
            scannerMessage = "First live BPM confirmed. Change the Rekordbox pitch to a clearly different value, then confirm the new live reading."
        }
        saveCalibrationState()
    }

    func inspectKnownLayout() {
        guard !isInspectingKnownLayout, let version = rekordboxVersion else { return }
        let offsetsURL = projectDirectory.appendingPathComponent("data/offsets-macos")
        guard FileManager.default.fileExists(atPath: offsetsURL.path) else {
            scannerMessage = "The offsets-macos reference file is unavailable."
            return
        }
        let task = Process()
        let pipe = Pipe()
        task.executableURL = engineURL
        task.currentDirectoryURL = projectDirectory
        task.arguments = ["--inspect-known-layout", offsetsURL.path, version]
        task.standardOutput = pipe
        task.standardError = pipe
        task.terminationHandler = { [weak self] task in
            let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            Task { @MainActor in
                guard let self else { return }
                self.isInspectingKnownLayout = false
                let rows = output.components(separatedBy: .newlines)
                    .filter { $0.hasPrefix("RKBX_LAYOUT\t") }
                self.knownLayoutResults = rows
                self.knownANLZBeatgridCount = rows.filter {
                    $0.contains("\tdat_exists=true") && $0.contains("\tdat_parsed=true") && !$0.contains("\tbeats=0")
                }.count
                self.knownANLZPhraseCount = rows.filter {
                    $0.contains("\text_exists=true") && $0.contains("\text_parsed=true") && !$0.contains("\tphrases=0")
                }.count
                self.scannerMessage = task.terminationStatus == 0
                    ? "Known-layout observation captured for \(rows.count) deck(s). Change tracks and repeat to verify that metadata and ANLZ references follow the correct deck."
                    : (output.isEmpty ? "Known-layout inspection failed." : output)
            }
        }
        do {
            try task.run()
            isInspectingKnownLayout = true
            scannerMessage = "Reading the configured \(version) deck structures in read-only mode…"
        } catch {
            scannerMessage = "Unable to start known-layout inspection: \(error.localizedDescription)"
        }
    }

    func validateNearestOffsetTemplate() {
        guard !isValidatingTemplate, let targetVersion = rekordboxVersion else { return }
        let offsetsURL = projectDirectory.appendingPathComponent("data/offsets-macos")
        guard let contents = try? String(contentsOf: offsetsURL, encoding: .utf8) else {
            scannerMessage = "The offsets-macos template file is unavailable."
            return
        }
        let versions = contents.components(separatedBy: .newlines).compactMap { line -> (String, [Int])? in
            let text = line.trimmingCharacters(in: .whitespaces)
            let numbers = text.split(separator: ".").compactMap { Int($0) }
            return numbers.count == 3 ? (text, numbers) : nil
        }
        let targetNumbers = targetVersion.split(separator: ".").compactMap { Int($0) }
        guard targetNumbers.count == 3 else { return }
        func lessOrEqual(_ lhs: [Int], _ rhs: [Int]) -> Bool {
            for index in 0..<3 where lhs[index] != rhs[index] { return lhs[index] < rhs[index] }
            return true
        }
        let source = versions.filter { lessOrEqual($0.1, targetNumbers) }
            .max { left, right in
                for index in 0..<3 where left.1[index] != right.1[index] { return left.1[index] < right.1[index] }
                return false
            } ?? versions.last
        guard let source else {
            scannerMessage = "No previous offset template is available."
            return
        }
        let task = Process()
        let pipe = Pipe()
        task.executableURL = engineURL
        task.currentDirectoryURL = projectDirectory
        task.arguments = ["--validate-offset-template", offsetsURL.path, source.0]
        task.standardOutput = pipe
        task.standardError = pipe
        task.terminationHandler = { [weak self] task in
            let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            Task { @MainActor in
                guard let self else { return }
                self.isValidatingTemplate = false
                guard task.terminationStatus == 0 else {
                    self.scannerMessage = output.isEmpty ? "Template validation failed." : output
                    return
                }
                self.templateSourceVersion = source.0
                self.templateFields = output.components(separatedBy: .newlines).compactMap { line in
                    guard line.hasPrefix("RKBX_TEMPLATE_FIELD\t") else { return nil }
                    let attributes = Dictionary(uniqueKeysWithValues: line.components(separatedBy: "\t").dropFirst().compactMap { item -> (String, String)? in
                        let parts = item.split(separator: "=", maxSplits: 1).map(String.init)
                        return parts.count == 2 ? (parts[0], parts[1]) : nil
                    })
                    guard let field = attributes["field"], let deck = Int(attributes["deck"] ?? "") else { return nil }
                    return OffsetTemplateField(field: field, deck: deck,
                                               path: attributes["path"] ?? "",
                                               address: attributes["address"] ?? "",
                                               value: attributes["value"] ?? "",
                                               candidate: attributes["status"] == "candidate")
                }
                self.confirmedTemplateFieldIDs.removeAll()
                self.generatedOffsetsEntry = ""
                let candidates = self.templateFields.filter(\.candidate).count
                self.scannerMessage = "Template \(source.0) tested against Rekordbox \(targetVersion): \(candidates) of \(self.templateFields.count) fields produced plausible live candidates. Every candidate still requires behavioral confirmation."
                self.saveCalibrationState()
            }
        }
        do {
            try task.run()
            isValidatingTemplate = true
            scannerMessage = "Testing the nearest offset template (\(source.0)) against Rekordbox \(targetVersion)…"
        } catch {
            scannerMessage = "Unable to start template validation: \(error.localizedDescription)"
        }
    }

    /// Re-read only the paths produced by this calibration. Step 7 must not
    /// fall back to a previous Rekordbox version because that replaces the
    /// discovered paths and can display metadata from the wrong layout.
    func refreshDiscoveredLiveValues() {
        guard !isValidatingTemplate, let version = rekordboxVersion else { return }
        func path(_ field: String, _ deck: Int) -> String? {
            // A newly restart-validated Master Index path must supersede the
            // stale Step 7 row produced by an earlier scan.
            if field == "master_index", deck == 0, let parsed = parsedPointerPath(masterIndexStablePointerPath) {
                return "\(parsed.root.replacingOccurrences(of: "root+0x", with: "")) \(parsed.offsets)"
            }
            if let stored = templateFields.first(where: { $0.field == field && $0.deck == deck })?.path {
                return stored
            }
            guard (field == "current_bpm" || field == "sample_position"), (1...4).contains(deck) else { return nil }
            let fields = selectedCommonDeckPath.components(separatedBy: "\t")
            guard let root = fields.first(where: { $0.hasPrefix("root+0x") }),
                  let rawOffsets = fields.first(where: { $0.hasPrefix("offsets=") })?.dropFirst("offsets=".count),
                  let selectorIndex = fields.first(where: { $0.hasPrefix("selector_index=") }).flatMap({ Int($0.dropFirst("selector_index=".count)) }) else { return nil }
            var offsets = rawOffsets.split(separator: " ").map(String.init)
            let selectors = ["0", "8", "10", "18"]
            guard offsets.indices.contains(selectorIndex), !offsets.isEmpty else { return nil }
            offsets[selectorIndex] = selectors[deck - 1]
            if field == "sample_position" { offsets[offsets.count - 1] = "120" }
            return "\(root.replacingOccurrences(of: "root+0x", with: "")) \(offsets.joined(separator: " "))"
        }
        guard let master = path("master_index", 0) else {
            scannerMessage = "The discovered Master Deck Index path is missing. Return to Step 4."
            return
        }
        var lines = [version, master, ""]
        for deck in 1...4 {
            guard let bpm = path("current_bpm", deck),
                  let position = path("sample_position", deck),
                  let track = path("track_info", deck),
                  let anlz = path("anlz_path", deck) else {
                scannerMessage = "Deck \(deck) is missing a discovered path. Return to its discovery step."
                return
            }
            lines.append(contentsOf: [bpm, position, track, anlz, ""])
        }
        let snapshotURL = pointerListsDirectory.appendingPathComponent("live-discovered-paths.offsets")
        do {
            try FileManager.default.createDirectory(at: pointerListsDirectory, withIntermediateDirectories: true)
            try (lines.joined(separator: "\n") + "\n\n").write(to: snapshotURL, atomically: true, encoding: .utf8)
        } catch {
            scannerMessage = "Unable to prepare the live-path snapshot: \(error.localizedDescription)"
            return
        }

        let previous = Dictionary(uniqueKeysWithValues: templateFields.map { ($0.id, $0) })
        let task = Process()
        let pipe = Pipe()
        task.executableURL = engineURL
        task.currentDirectoryURL = projectDirectory
        task.arguments = ["--validate-offset-template", snapshotURL.path, version]
        task.standardOutput = pipe
        task.standardError = pipe
        task.terminationHandler = { [weak self] task in
            let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            Task { @MainActor in
                guard let self else { return }
                self.isValidatingTemplate = false
                guard task.terminationStatus == 0 else {
                    self.scannerMessage = output.isEmpty ? "Live-path refresh failed." : output
                    return
                }
                let refreshed: [OffsetTemplateField] = output.components(separatedBy: .newlines).compactMap { line in
                    guard line.hasPrefix("RKBX_TEMPLATE_FIELD\t") else { return nil }
                    let attributes = Dictionary(uniqueKeysWithValues: line.components(separatedBy: "\t").dropFirst().compactMap { item -> (String, String)? in
                        let parts = item.split(separator: "=", maxSplits: 1).map(String.init)
                        return parts.count == 2 ? (parts[0], parts[1]) : nil
                    })
                    guard let field = attributes["field"], let deck = Int(attributes["deck"] ?? "") else { return nil }
                    return OffsetTemplateField(field: field, deck: deck,
                                               path: attributes["path"] ?? "",
                                               address: attributes["address"] ?? "",
                                               value: (attributes["value"] ?? "").replacingOccurrences(of: "\\n", with: "\n"),
                                               candidate: attributes["status"] == "candidate")
                }
                guard refreshed.count == 17 else {
                    self.scannerMessage = "Live refresh returned \(refreshed.count) of 17 fields; the existing calibration was preserved."
                    return
                }
                self.templateFields = refreshed
                self.confirmedTemplateFieldIDs = self.confirmedTemplateFieldIDs.filter { id in
                    guard let old = previous[id], let new = refreshed.first(where: { $0.id == id }) else { return false }
                    return new.candidate && old.path == new.path && old.address == new.address && old.value == new.value
                }
                self.generatedOffsetsEntry = ""
                let valid = refreshed.filter(\.candidate).count
                self.scannerMessage = "Current Rekordbox state refreshed through the 17 discovered paths: \(valid) fields are readable. ANLZ rows report DAT/EXT parsing evidence for the tracks loaded now."
                self.saveCalibrationState()
            }
        }
        do {
            try task.run()
            isValidatingTemplate = true
            scannerMessage = "Refreshing the 17 discovered paths from the current Rekordbox process…"
        } catch {
            scannerMessage = "Unable to start the live-path refresh: \(error.localizedDescription)"
        }
    }

    func validateDiscoveredDeckAddresses() {
        guard !isValidatingTemplate, let targetVersion = rekordboxVersion else { return }
        guard !selectedCommonDeckPath.isEmpty, commonDeckRootValidationCount >= 2 else {
            scannerMessage = "Step 4 requires one complete common-deck path to survive two Step 3 restart rescans."
            return
        }
        let offsetsURL = projectDirectory.appendingPathComponent("data/offsets-macos")
        guard let contents = try? String(contentsOf: offsetsURL, encoding: .utf8) else {
            scannerMessage = "The offsets-macos template file is unavailable."
            return
        }
        let versions = contents.components(separatedBy: .newlines).compactMap { line -> (String, [Int])? in
            let text = line.trimmingCharacters(in: .whitespaces)
            let numbers = text.split(separator: ".").compactMap { Int($0) }
            return numbers.count == 3 ? (text, numbers) : nil
        }
        let target = targetVersion.split(separator: ".").compactMap { Int($0) }
        guard target.count == 3 else { return }
        func lessOrEqual(_ lhs: [Int], _ rhs: [Int]) -> Bool {
            for index in 0..<3 where lhs[index] != rhs[index] { return lhs[index] < rhs[index] }
            return true
        }
        guard let source = versions.filter({ lessOrEqual($0.1, target) }).max(by: { left, right in
            for index in 0..<3 where left.1[index] != right.1[index] { return left.1[index] < right.1[index] }
            return false
        }) else {
            scannerMessage = "No previous offset template is available."
            return
        }
        let task = Process()
        let pipe = Pipe()
        task.executableURL = engineURL
        task.currentDirectoryURL = projectDirectory
        let pathFields = selectedCommonDeckPath.components(separatedBy: "\t")
        let pathAttributes = Dictionary(uniqueKeysWithValues: pathFields.dropFirst(2).compactMap { item -> (String, String)? in
            let parts = item.split(separator: "=", maxSplits: 1).map(String.init)
            return parts.count == 2 ? (parts[0], parts[1]) : nil
        })
        guard pathFields.count > 1,
              let selectorIndex = pathAttributes["selector_index"],
              let offsets = pathAttributes["offsets"] else {
            scannerMessage = "The retained common-deck path is incomplete. Return to Step 3 and analyze it again."
            return
        }
        var validationArguments = ["--validate-common-layout-anchor", offsetsURL.path, source.0, pathFields[1], selectorIndex, offsets]
        if let masterPath = preferredMasterBPMPath() {
            validationArguments.append(contentsOf: [masterPath.root, masterPath.offsets])
            if let indexPath = parsedPointerPath(masterIndexStablePointerPath) {
                validationArguments.append(contentsOf: [indexPath.root, indexPath.offsets])
            }
        }
        task.arguments = validationArguments
        task.standardOutput = pipe
        task.standardError = pipe
        task.terminationHandler = { [weak self] task in
            let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            Task { @MainActor in
                guard let self else { return }
                self.isValidatingTemplate = false
                guard task.terminationStatus == 0 else {
                    self.scannerMessage = output.isEmpty ? "Discovered-address validation failed." : output
                    return
                }
                self.templateSourceVersion = source.0
                if let masterLine = output.components(separatedBy: .newlines).first(where: { $0.hasPrefix("RKBX_MASTER_BPM_REFERENCE\t") }) {
                    let masterAttributes = Dictionary(uniqueKeysWithValues: masterLine.components(separatedBy: "\t").dropFirst().compactMap { item -> (String, String)? in
                        let parts = item.split(separator: "=", maxSplits: 1).map(String.init); return parts.count == 2 ? (parts[0], parts[1]) : nil
                    })
                    self.validatedMasterBPMPath = masterAttributes["path"] ?? ""
                    self.validatedMasterBPMAddress = masterAttributes["address"] ?? ""
                    self.validatedMasterBPMValue = masterAttributes["value"] ?? ""
                }
                self.templateFields = output.components(separatedBy: .newlines).compactMap { line in
                    guard line.hasPrefix("RKBX_TEMPLATE_FIELD\t") else { return nil }
                    let attributes = Dictionary(uniqueKeysWithValues: line.components(separatedBy: "\t").dropFirst().compactMap { item -> (String, String)? in
                        let parts = item.split(separator: "=", maxSplits: 1).map(String.init)
                        return parts.count == 2 ? (parts[0], parts[1]) : nil
                    })
                    guard let field = attributes["field"], let deck = Int(attributes["deck"] ?? "") else { return nil }
                    return OffsetTemplateField(field: field, deck: deck,
                                               path: attributes["path"] ?? "",
                                               address: attributes["address"] ?? "",
                                               value: attributes["value"] ?? "",
                                               candidate: attributes["status"] == "candidate")
                }
                self.confirmedTemplateFieldIDs.removeAll()
                self.generatedOffsetsEntry = ""
                let candidates = self.templateFields.filter(\.candidate).count
                self.scannerMessage = "Common-root test complete: \(candidates) of 17 fields validated from the Step 2 root after Step 3 restart confirmation. Remaining fields require their structural branches."
                self.saveCalibrationState()
            }
        }
        do {
            try task.run()
            isValidatingTemplate = true
            scannerMessage = "Testing 7.2.18 internal BPM/position offsets from the restart-confirmed common deck root…"
        } catch {
            scannerMessage = "Unable to start discovered-address validation: \(error.localizedDescription)"
        }
    }

    func scanTrackInfoTitle(_ title: String) {
        guard !isScanningMemory else { return }
        let normalized = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { scannerMessage = "Enter the exact title displayed by Rekordbox."; return }
        do { try FileManager.default.createDirectory(at: pointerListsDirectory, withIntermediateDirectories: true) }
        catch { scannerMessage = "Unable to create the pointer-list directory: \(error.localizedDescription)"; return }
        let output = pointerListsDirectory.appendingPathComponent("track-info-addresses.txt")
        runPointerFileOperation(arguments: ["--scan-exact-text", "Title: \(normalized)", output.path], initialMessage: "Scanning all readable Rekordbox memory for the exact TrackInfo title…") { [weak self] result in
            guard let self, let summary = result.components(separatedBy: .newlines).last(where: { $0.hasPrefix("RKBX_TEXT_SCAN\t") }) else { return }
            self.trackInfoAddressListPath = output.path
            self.trackInfoCandidateCount = Self.integerField("count", in: summary) ?? 0
            self.trackInfoPointerListPath = ""; self.trackInfoPointerRescanCount = 0; self.trackInfoStablePointerPath = ""
            self.scannerMessage = "TrackInfo first scan retained \(self.trackInfoCandidateCount) exact Title: address(es). Save the complete pointer list before changing the track."
            self.saveCalibrationState()
        }
    }

    func scanAllTrackInfoStructures() {
        do { try FileManager.default.createDirectory(at: pointerListsDirectory, withIntermediateDirectories: true) }
        catch { scannerMessage="Unable to create the pointer-list directory: \(error.localizedDescription)";return }
        guard !selectedCommonDeckRoot.isEmpty else { scannerMessage = "TrackInfo discovery requires the common deck root confirmed in Steps 2 and 3."; return }
        let output=pointerListsDirectory.appendingPathComponent("track-info-local-spider.ptr")
        let offsets=projectDirectory.appendingPathComponent("data/offsets-macos").path
        let reference=templateSourceVersion.isEmpty ? "7.2.18" : templateSourceVersion
        runPointerFileOperation(arguments:["--discover-trackinfo-local-spider",selectedCommonDeckRoot,offsets,reference,output.path],initialMessage:"Comparing the four validated deck objects with a local Structure Spider around the \(reference) TrackInfo layout…") { [weak self] result in
            guard let self,let summary=result.components(separatedBy:.newlines).last(where:{$0.hasPrefix("RKBX_TRACKINFO_LOCAL_SPIDER_COMPLETE\t")})else{return}
            self.trackInfoPointerListPath=output.path
            self.trackInfoPointerPathCount=Self.integerField("paths",in:summary) ?? 0
            self.trackInfoCandidateCount=self.trackInfoPointerPathCount
            self.trackInfoPointerRescanCount=0;self.trackInfoFourDecksValidated=false
            self.trackInfoFirstObservedValues = []
            self.scannerMessage="The local Structure Spider found one coherent four-deck TrackInfo layout with \(self.trackInfoPointerPathCount) paths. Reading its four current titles for review…"
            self.saveCalibrationState()
            self.analyzeCommonTrackInfoStructure()
        }
    }

    private func scanTrackInfoFromConfirmedDeckRoot() {
        guard !selectedCommonDeckRoot.isEmpty, !trackInfoAddressListPath.isEmpty else {
            scannerMessage = "TrackInfo discovery requires the common four-deck root confirmed in Steps 2 and 3."
            return
        }
        let output = pointerListsDirectory.appendingPathComponent("track-info-anchored.ptr")
        runPointerFileOperation(
            arguments: ["--scan-trackinfo-from-deck-root", selectedCommonDeckRoot, trackInfoAddressListPath, output.path],
            initialMessage: "Following every TrackInfo reverse-reference branch until it reaches a validated live deck object…"
        ) { [weak self] result in
            guard let self, let summary = result.components(separatedBy: .newlines).last(where: { $0.hasPrefix("RKBX_TRACKINFO_ANCHORED_COMPLETE\t") }) else { return }
            self.trackInfoPointerListPath = output.path
            self.trackInfoPointerPathCount = Self.integerField("paths", in: summary) ?? 0
            self.scannerMessage = "Anchored TrackInfo search saved \(self.trackInfoPointerPathCount) complete path(s). Change all four tracks, then confirm that the tracks were changed."
            self.saveCalibrationState()
        }
    }

    func rescanAllTrackInfoStructures() {
        guard hasAnchoredTrackInfoPointerList else { scannerMessage = "Start the new anchored TrackInfo discovery first."; return }
        runPointerFileOperation(arguments:["--validate-anchored-trackinfo",trackInfoPointerListPath],initialMessage:"Resolving the saved Deck 1-derived paths against the four newly loaded tracks…") { [weak self] result in
            guard let self,result.contains("RKBX_TRACKINFO_ANCHORED_VALID\t")else{return}
            self.trackInfoPointerRescanCount += 1
            self.scannerMessage="The Deck 1-derived structure still resolves four live TrackInfo values after the track change. Reading the four titles for review…"
            self.saveCalibrationState()
            self.analyzeCommonTrackInfoStructure()
        }
    }

    private func scanChangedTrackInfoAnchors(_ addresses: URL) {
        let changed = pointerListsDirectory.appendingPathComponent("track-info-changed-anchored-\(trackInfoPointerRescanCount + 1).ptr")
        runPointerFileOperation(
            arguments: ["--scan-trackinfo-from-deck-root", selectedCommonDeckRoot, addresses.path, changed.path],
            initialMessage: "Discovering the changed TrackInfo structures independently from the confirmed deck objects…"
        ) { [weak self] result in
            guard let self, result.contains("RKBX_TRACKINFO_ANCHORED_COMPLETE\t") else { return }
            let retained = self.pointerListsDirectory.appendingPathComponent("track-info-stable-\(self.trackInfoPointerRescanCount + 1).ptr")
            self.runPointerFileOperation(
                arguments: ["--intersect-anchored-trackinfo", self.trackInfoPointerListPath, changed.path, retained.path],
                initialMessage: "Keeping only TrackInfo paths independently discovered before and after the track changes…"
            ) { [weak self] intersection in
                guard let self, let summary = intersection.components(separatedBy: .newlines).last(where: { $0.hasPrefix("RKBX_TRACKINFO_INTERSECTION\t") }) else { return }
                self.trackInfoPointerListPath = retained.path
                self.trackInfoPointerPathCount = Self.integerField("paths", in: summary) ?? 0
                self.trackInfoPointerRescanCount += 1
                self.scannerMessage = "Changed-track validation retained \(self.trackInfoPointerPathCount) structural path(s) shared by all four decks. Reading the four live titles…"
                self.saveCalibrationState()
                self.analyzeCommonTrackInfoStructure()
            }
        }
    }

    func analyzeCommonTrackInfoStructure() {
        guard !trackInfoPointerListPath.isEmpty else{return}
        runPointerFileOperation(arguments:["--validate-anchored-trackinfo",trackInfoPointerListPath],initialMessage:"Reading every anchored path and selecting one live TrackInfo structure for each deck…") { [weak self] result in
            guard let self,let row=result.components(separatedBy:.newlines).first(where:{$0.hasPrefix("RKBX_TRACKINFO_ANCHORED_VALID\t")})else{return}
            let attrs=Dictionary(uniqueKeysWithValues:row.components(separatedBy:"\t").dropFirst().compactMap{item->(String,String)? in let p=item.split(separator:"=",maxSplits:1).map(String.init);return p.count==2 ? (p[0],p[1]):nil})
            self.templateFields.removeAll{$0.field=="track_info"}
            let root=self.selectedCommonDeckRoot.replacingOccurrences(of:"root+0x",with:"")
            for deck in 1...4 { let value=(attrs["value\(deck)"] ?? "").replacingOccurrences(of:"\\n",with:"\n");let path=attrs["path\(deck)"] ?? "";let address=attrs["address\(deck)"] ?? "";self.templateFields.append(OffsetTemplateField(field:"track_info",deck:deck,path:"\(root) \(path)",address:address,value:value,candidate:!path.isEmpty && !address.isEmpty && value.hasPrefix("Title: "))) }
            self.trackInfoStablePointerPath="\(self.selectedCommonDeckRoot) (Deck 1 discovery with three locally derived deck paths)";self.trackInfoFourDecksValidated=false
            self.scannerMessage="Four distinct TrackInfo values were read. Compare every displayed title with the corresponding Rekordbox deck, then confirm the association."
            self.saveCalibrationState()
        }
    }

    func confirmTrackInfoTitles() {
        let fields = templateFields.filter { $0.field == "track_info" && $0.candidate }.sorted { $0.deck < $1.deck }
        guard fields.count == 4 else {
            scannerMessage = "Four readable TrackInfo values are required before confirmation."
            return
        }
        let values = fields.map(\.value)
        if trackInfoFirstObservedValues.isEmpty {
            trackInfoFirstObservedValues = values
            trackInfoPointerRescanCount = 1
            trackInfoFourDecksValidated = false
            scannerMessage = "First four titles confirmed. Load a different track on every deck, then re-read the same four paths."
        } else {
            guard zip(values, trackInfoFirstObservedValues).allSatisfy({ pair in pair.0 != pair.1 }) else {
                scannerMessage = "At least one TrackInfo path still returns its previous title. This candidate is a cache object and cannot be validated."
                return
            }
            trackInfoPointerRescanCount = 2
            trackInfoFourDecksValidated = true
            scannerMessage = "The user confirmed two distinct four-title sets through the same four paths. TrackInfo is behaviorally validated."
        }
        saveCalibrationState()
    }

    func rereadSelectedTrackInfoPaths() {
        guard !trackInfoFirstObservedValues.isEmpty, !trackInfoPointerListPath.isEmpty else {
            scannerMessage = "Confirm the first four displayed titles before changing tracks."
            return
        }
        analyzeCommonTrackInfoStructure()
    }

    func rejectCachedTrackInfoPaths() {
        trackInfoFourDecksValidated = false
        trackInfoFirstObservedValues = []
        trackInfoPointerRescanCount = 0
        templateFields.removeAll { $0.field == "track_info" }
        confirmedTemplateFieldIDs = confirmedTemplateFieldIDs.filter { !$0.hasPrefix("track_info-") && !$0.hasPrefix("anlz_path-") }
        generatedOffsetsEntry = ""
        try? FileManager.default.removeItem(at: pointerListsDirectory.appendingPathComponent("track-info-exact-selected.ptr"))
        scannerMessage = "The previous TrackInfo paths were rejected as cached objects. Enter the four titles currently displayed by Rekordbox in Step 5; only an exact four-deck match can validate the replacement paths."
        saveCalibrationState()
    }

    func resetTrackInfoDiscovery() {
        if let pointerScanProcess, pointerScanProcess.isRunning { pointerScanProcess.terminate() }
        isScanningMemory = false
        self.pointerScanProcess = nil
        trackInfoAddressListPath = ""
        trackInfoCandidateCount = 0
        trackInfoPointerListPath = ""
        trackInfoPointerPathCount = 0
        trackInfoPointerRescanCount = 0
        trackInfoStablePointerPath = ""
        trackInfoFourDecksValidated = false
        trackInfoFirstObservedValues = []
        templateFields.removeAll { $0.field == "track_info" }
        confirmedTemplateFieldIDs = confirmedTemplateFieldIDs.filter { !$0.hasPrefix("track_info-") }
        pointerScanProgress = ""
        try? FileManager.default.removeItem(at: pointerListsDirectory.appendingPathComponent("track-info-exact-selected.ptr"))
        scannerMessage = "TrackInfo Step 5 was reset. Steps 1–4 remain unchanged. Start a new Deck 1 discovery when ready."
        saveCalibrationState()
    }

    func filterTrackInfoTitle(_ title: String) {
        guard !isScanningMemory, !trackInfoPointerListPath.isEmpty else { return }
        let normalized = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { scannerMessage = "Enter the second exact title displayed by Rekordbox."; return }
        let output = pointerListsDirectory.appendingPathComponent("track-info-new-addresses-\(trackInfoPointerRescanCount + 1).txt")
        runPointerFileOperation(arguments: ["--scan-exact-text", "Title: \(normalized)", output.path], initialMessage: "Searching independently for the new TrackInfo title address…") { [weak self] result in
            guard let self, let summary = result.components(separatedBy: .newlines).last(where: { $0.hasPrefix("RKBX_TEXT_SCAN\t") }) else { return }
            self.trackInfoAddressListPath = output.path
            self.trackInfoCandidateCount = Self.integerField("count", in: summary) ?? 0
            self.rescanTrackInfoToNewAddresses(output)
        }
    }

    private func rescanTrackInfoToNewAddresses(_ addresses: URL) {
        let output = pointerListsDirectory.appendingPathComponent("track-info-rescan-\(trackInfoPointerRescanCount + 1).ptr")
        runPointerFileOperation(arguments: ["--rescan-pointer-file-to-addresses", trackInfoPointerListPath, output.path, addresses.path], initialMessage: "Rescanning the complete TrackInfo pointer list toward the newly found title address…") { [weak self] result in
            guard let self, let summary = result.components(separatedBy: .newlines).last(where: { $0.hasPrefix("RKBX_ADDRESS_RESCAN_COMPLETE\t") }) else { return }
            let valid = Self.integerField("valid", in: summary) ?? 0
            guard valid > 0 else {
                self.scannerMessage = "No saved TrackInfo path reached any newly found title address. This rescan was not counted. Verify the exact title; if it is correct, rebuild the complete pointer list from Part 1."
                return
            }
            self.trackInfoPointerPathCount = valid
            self.trackInfoPointerRescanCount += 1
            if let best = result.components(separatedBy: .newlines).first(where: { $0.hasPrefix("RKBX_ADDRESS_BEST_PATH\t") }) {
                let fields = best.components(separatedBy: "\t"); if fields.count >= 4 { self.trackInfoStablePointerPath = "\(fields[2]) \(fields[3])" }
            }
            self.scannerMessage = "TrackInfo new-address rescan \(self.trackInfoPointerRescanCount) retained \(self.trackInfoPointerPathCount) complete path(s)."
            self.saveCalibrationState()
            self.analyzeCommonTrackInfoStructure()
        }
    }

    func scanTrackInfoPointerList() {
        guard let text = try? String(contentsOfFile: trackInfoAddressListPath, encoding: .utf8) else { return }
        let addresses = text.components(separatedBy: .newlines).compactMap { line -> String? in
            guard line.hasPrefix("0x") else { return nil }
            return line.split(separator: "\t").first.map(String.init)
        }
        guard !addresses.isEmpty else { scannerMessage = "No behaviorally retained TrackInfo address is available."; return }
        let output = pointerListsDirectory.appendingPathComponent("track-info.ptr")
        runPointerFileOperation(arguments: ["--pointer-scan-file"] + addresses + [output.path], initialMessage: "Saving the complete TrackInfo pointer list for every retained address…") { [weak self] result in
            guard let self, let summary = result.components(separatedBy: .newlines).last(where: { $0.hasPrefix("RKBX_POINTER_COMPLETE\t") }) else { return }
            self.trackInfoPointerListPath = output.path
            self.trackInfoPointerPathCount = Self.integerField("paths", in: summary) ?? 0
            self.trackInfoPointerRescanCount = 0; self.trackInfoStablePointerPath = ""
            self.scannerMessage = "Complete TrackInfo pointer list saved. Restart Rekordbox, reload a track, then rescan with its exact title."
            self.saveCalibrationState()
        }
    }

    func rescanTrackInfoPointerList(_ title: String) {
        let normalized = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trackInfoPointerListPath.isEmpty, !normalized.isEmpty else { return }
        let addresses = pointerListsDirectory.appendingPathComponent("track-info-restart-addresses-\(trackInfoPointerRescanCount + 1).txt")
        runPointerFileOperation(arguments: ["--scan-exact-text", "Title: \(normalized)", addresses.path], initialMessage: "Finding the current TrackInfo title at its new post-restart address…") { [weak self] result in
            guard let self, result.contains("RKBX_TEXT_SCAN\t") else { return }
            self.rescanTrackInfoToNewAddresses(addresses)
        }
    }

    func validateTrackInfoFourDecks(_ titles: [String]) {
        let values = titles.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard values.count == 4, values.allSatisfy({ !$0.isEmpty }), !trackInfoPointerListPath.isEmpty else { scannerMessage = "Enter the four exact titles currently loaded in Rekordbox."; return }
        let selectedPathsURL = pointerListsDirectory.appendingPathComponent("track-info-exact-selected.ptr")
        let validationInput = trackInfoPointerRescanCount == 0 ? trackInfoPointerListPath : selectedPathsURL.path
        runPointerFileOperation(arguments: ["--validate-trackinfo-paths-exact", validationInput] + values, initialMessage: trackInfoPointerRescanCount == 0
            ? "Selecting paths that exactly match the first four current Rekordbox titles…"
            : "Verifying that the same four paths followed the second set of loaded tracks…") { [weak self] result in
            guard let self, let row = result.components(separatedBy: .newlines).first(where: { $0.hasPrefix("RKBX_TRACK_EXACT\t") }) else { return }
            let attrs = Dictionary(uniqueKeysWithValues: row.components(separatedBy: "\t").dropFirst().compactMap { item -> (String,String)? in let p=item.split(separator:"=",maxSplits:1).map(String.init); return p.count==2 ? (p[0],p[1]):nil })
            self.templateFields.removeAll { $0.field == "track_info" }
            var selectedRows = ["RKBX_POINTER_LIST\t2", "METHOD\ttrackinfo-exact-two-state-validation"]
            for deck in 1...4 {
                guard let root = attrs["root\(deck)"], let path = attrs["path\(deck)"],
                      let address = attrs["address\(deck)"], let value = attrs["value\(deck)"] else { return }
                self.templateFields.append(OffsetTemplateField(field: "track_info", deck: deck,
                                                               path: "\(root.replacingOccurrences(of: "root+0x", with: "")) \(path)",
                                                               address: address,
                                                               value: value.replacingOccurrences(of: "\\n", with: "\n"), candidate: true))
                selectedRows.append("TRACK_PATH\tdeck=\(deck)\t\(root)\t\(path)")
            }
            self.trackInfoStablePointerPath = "Four deck-specific structural paths matched the exact current titles"
            if self.trackInfoPointerRescanCount == 0 {
                selectedRows.append("COMPLETE\tpaths=4")
                do {
                    try (selectedRows.joined(separator: "\n") + "\n").write(to: selectedPathsURL, atomically: true, encoding: .utf8)
                } catch {
                    self.scannerMessage = "The first title set matched, but the selected-path file could not be saved: \(error.localizedDescription)"
                    return
                }
                self.trackInfoPointerRescanCount = 1
                self.trackInfoFourDecksValidated = false
                self.scannerMessage = "First title set matched exactly. Now load four different tracks, replace the four title fields, and validate again. The same paths must follow the new tracks."
            } else {
                self.trackInfoPointerRescanCount = 2
                self.trackInfoFourDecksValidated = true
                self.scannerMessage = "The same four TrackInfo paths followed two distinct sets of loaded tracks. Cached title objects were rejected."
            }
            self.saveCalibrationState()
        }
    }

    func scanANLZPaths() {
        let output = pointerListsDirectory.appendingPathComponent("anlz-addresses.txt")
        runPointerFileOperation(arguments: ["--scan-anlz-dat", output.path], initialMessage: "Scanning readable Rekordbox memory for every ANLZ .DAT path…") { [weak self] result in
            guard let self, let summary = result.components(separatedBy: .newlines).last(where: { $0.hasPrefix("RKBX_ANLZ_SCAN\t") }) else { return }
            self.anlzAddressListPath = output.path; self.anlzCandidateCount = Self.integerField("count", in: summary) ?? 0
            self.anlzPointerListPath = ""; self.anlzPointerSnapshotPath = ""; self.anlzPointerRescanCount = 0; self.anlzStablePointerPath = ""
            self.scannerMessage = "ANLZ inventory found \(self.anlzCandidateCount) readable .DAT destination(s). Searching for a new module-relative root with the 7.2.18 internal shape as a hypothesis…"
            self.saveCalibrationState()
            self.discoverANLZReferenceLayout()
        }
    }

    private func discoverANLZReferenceLayout() {
        guard !anlzAddressListPath.isEmpty else { return }
        let output = pointerListsDirectory.appendingPathComponent("anlz-reference-layout.ptr")
        let offsets = projectDirectory.appendingPathComponent("data/offsets-macos").path
        runPointerFileOperation(arguments: ["--discover-anlz-reference-layout", anlzAddressListPath, offsets, "7.2.18", output.path], initialMessage: "Searching for a new four-deck ANLZ root; the 7.2.18 internal shape is used only as a controlled hypothesis…") { [weak self] result in
            guard let self, let summary = result.components(separatedBy: .newlines).last(where: { $0.hasPrefix("RKBX_ANLZ_REFERENCE_LAYOUT_COMPLETE\t") }) else { return }
            self.anlzPointerListPath = output.path
            self.anlzPointerPathCount = Self.integerField("paths", in: summary) ?? 0
            let root = summary.split(separator: "\t").first(where: { $0.hasPrefix("root=") }).map { String($0.dropFirst(5)) } ?? ""
            let field = summary.split(separator: "\t").first(where: { $0.hasPrefix("field=") }).map { String($0.dropFirst(6)) } ?? ""
            self.anlzStablePointerPath = "\(root) 8/10/18/20 \(field) 0"
            self.scannerMessage = "A controlled four-deck ANLZ layout was found. Change the four tracks once, then validate the same paths against the new live files."
            self.saveCalibrationState()
        }
    }

    private func captureANLZPointerSnapshot() {
        guard !anlzAddressListPath.isEmpty else { return }
        let output = pointerListsDirectory.appendingPathComponent("anlz-pointer-slots.snapshot")
        runPointerFileOperation(arguments: ["--capture-anlz-pointer-slots", anlzAddressListPath, output.path], initialMessage: "Capturing every live pointer slot that currently references parsable ANLZ data…") { [weak self] result in
            guard let self, let summary = result.components(separatedBy: .newlines).last(where: { $0.hasPrefix("RKBX_ANLZ_POINTER_SNAPSHOT_COMPLETE\t") }) else { return }
            self.anlzPointerSnapshotPath = output.path
            let slots = Self.integerField("slots", in: summary) ?? 0
            self.scannerMessage = "ANLZ reference state captured from \(slots) pointer slot(s). Load different analyzed tracks on all four decks, then validate."
            self.saveCalibrationState()
        }
    }

    func filterANLZPaths() {
        guard !anlzPointerListPath.isEmpty else { return }
        validateANLZFourDecks()
    }

    private func filterChangedANLZPointerSlots(currentAddresses: URL) {
        let narrowed = pointerListsDirectory.appendingPathComponent("anlz-behavioral-destinations.txt")
        runPointerFileOperation(arguments: ["--filter-changed-anlz-pointer-slots", anlzPointerSnapshotPath, currentAddresses.path, narrowed.path], initialMessage: "Associating changed ANLZ destinations with the four changed deck tracks…") { [weak self] result in
            guard let self, let summary = result.components(separatedBy: .newlines).last(where: { $0.hasPrefix("RKBX_ANLZ_CHANGED_COMPLETE\t") }) else { return }
            let destinations = Self.integerField("destinations", in: summary) ?? 0
            self.anlzAddressListPath = narrowed.path
            self.anlzCandidateCount = destinations
            self.scannerMessage = "Behavioral ANLZ narrowing retained \(destinations) changed destination(s). Saving the complete pointer list for this reduced set…"
            self.saveCalibrationState()
            self.scanANLZPointerList()
        }
    }

    private func rescanANLZToNewAddresses(_ addresses: URL) {
        let output = pointerListsDirectory.appendingPathComponent("anlz-rescan-\(anlzPointerRescanCount + 1).ptr")
        runPointerFileOperation(arguments: ["--rescan-pointer-file-to-addresses", anlzPointerListPath, output.path, addresses.path], initialMessage: "Rescanning the complete ANLZ pointer list toward the newly found .DAT addresses…") { [weak self] result in
            guard let self, let summary = result.components(separatedBy: .newlines).last(where: { $0.hasPrefix("RKBX_ADDRESS_RESCAN_COMPLETE\t") }) else { return }
            let valid=Self.integerField("valid",in:summary) ?? 0
            guard valid > 0 else { self.anlzPointerPathCount=0;self.scannerMessage="No saved ANLZ path reached any newly found .DAT address. This rescan was not counted. Rebuild the complete pointer list from Part 1 before retrying.";return }
            self.anlzPointerListPath = output.path; self.anlzPointerPathCount = valid; self.anlzPointerRescanCount += 1
            if let best=result.components(separatedBy:.newlines).first(where:{$0.hasPrefix("RKBX_ADDRESS_BEST_PATH\t")}) { let fields=best.components(separatedBy:"\t");if fields.count>=4{self.anlzStablePointerPath="\(fields[2]) \(fields[3])"} }
            self.scannerMessage="ANLZ new-address rescan \(self.anlzPointerRescanCount) retained \(self.anlzPointerPathCount) complete path(s)."
            self.saveCalibrationState()
            self.validateANLZFourDecks()
        }
    }

    func scanANLZPointerList() {
        guard let text = try? String(contentsOfFile: anlzAddressListPath, encoding: .utf8) else { return }
        let addresses = text.components(separatedBy: .newlines).compactMap { $0.split(separator: "\t").first.map(String.init) }.filter { $0.hasPrefix("0x") }
        guard !addresses.isEmpty else { scannerMessage = "No retained ANLZ address is available."; return }
        let output = pointerListsDirectory.appendingPathComponent("anlz.ptr")
        runPointerFileOperation(arguments: ["--pointer-scan-file"] + addresses + [output.path], initialMessage: "Saving the complete pointer list for all retained ANLZ addresses…") { [weak self] result in
            guard let self, let summary = result.components(separatedBy: .newlines).last(where: { $0.hasPrefix("RKBX_POINTER_COMPLETE\t") }) else { return }
            self.anlzPointerListPath = output.path; self.anlzPointerPathCount = Self.integerField("paths", in: summary) ?? 0; self.anlzPointerRescanCount = 0
            guard self.anlzPointerPathCount > 0 else {
                self.anlzPointerListPath = ""
                self.scannerMessage = "The behaviorally narrowed ANLZ destinations produced no complete pointer path."
                self.saveCalibrationState()
                return
            }
            self.scannerMessage = "Complete narrowed ANLZ pointer list saved. Validating its four-deck structure now…"
            self.saveCalibrationState()
            self.validateANLZFourDecks()
        }
    }

    func rescanANLZPointerList() {
        guard !anlzPointerListPath.isEmpty else { return }
        let addresses=pointerListsDirectory.appendingPathComponent("anlz-restart-addresses-\(anlzPointerRescanCount + 1).txt")
        runPointerFileOperation(arguments:["--scan-anlz-dat",addresses.path],initialMessage:"Finding the current ANLZ paths at their new post-restart addresses…") { [weak self] result in
            guard let self,result.contains("RKBX_ANLZ_SCAN\t") else{return};self.rescanANLZToNewAddresses(addresses)
        }
    }

    func validateANLZFourDecks() {
        guard !anlzPointerListPath.isEmpty else { return }
        runPointerFileOperation(arguments: ["--validate-anlz-path-four-decks", anlzPointerListPath], initialMessage: "Testing every surviving ANLZ path against four distinct readable and parsable deck files…") { [weak self] result in
            guard let self, let row=result.components(separatedBy:.newlines).first(where:{$0.hasPrefix("RKBX_ANLZ_COMMON\t")}) else{return}
            let attrs=Dictionary(uniqueKeysWithValues:row.components(separatedBy:"\t").dropFirst().compactMap{item->(String,String)? in let p=item.split(separator:"=",maxSplits:1).map(String.init);return p.count==2 ? (p[0],p[1]):nil})
            guard let root=attrs["root"],let addresses=attrs["addresses"]?.split(separator:",").map(String.init),let values=attrs["values"]?.split(separator:"|",omittingEmptySubsequences:false).map(String.init)else{return}
            self.templateFields.removeAll{$0.field=="anlz_path"}
            if let exact=attrs["deck_offsets"]?.split(separator:"|",omittingEmptySubsequences:false).map(String.init),exact.count==4 {
                for deck in 0..<4{self.templateFields.append(OffsetTemplateField(field:"anlz_path",deck:deck+1,path:"\(root.replacingOccurrences(of:"root+0x",with:"")) \(exact[deck])",address:deck<addresses.count ? addresses[deck]:"",value:deck<values.count ? values[deck]:"",candidate:true))}
                self.anlzStablePointerPath="\(root) \(exact.joined(separator:" | "))"
            } else {
                guard let rawOffsets=attrs["offsets"],let index=Int(attrs["selector_index"] ?? "") else{return}
                let baseOffsets=rawOffsets.split(separator:" ").map(String.init);let selectors=["0","8","10","18"]
                for deck in 0..<4{var offsets=baseOffsets;if offsets.indices.contains(index){offsets[index]=selectors[deck]};self.templateFields.append(OffsetTemplateField(field:"anlz_path",deck:deck+1,path:"\(root.replacingOccurrences(of:"root+0x",with:"")) \(offsets.joined(separator:" "))",address:deck<addresses.count ? addresses[deck]:"",value:deck<values.count ? values[deck]:"",candidate:true))}
                self.anlzStablePointerPath="\(root) \(rawOffsets)"
            }
            self.anlzFourDecksValidated=true
            self.scannerMessage="One ANLZ structure was validated through four distinct live .DAT paths; every file parsed successfully."
            self.saveCalibrationState()
        }
    }

    var templateReadyForGeneration: Bool {
        templateFields.count == 17
            && templateFields.allSatisfy(\.candidate)
            && Set(templateFields.map(\.id)).isSubset(of: confirmedTemplateFieldIDs)
    }

    func setTemplateFieldConfirmed(_ field: OffsetTemplateField, confirmed: Bool) {
        if confirmed { confirmedTemplateFieldIDs.insert(field.id) }
        else { confirmedTemplateFieldIDs.remove(field.id) }
        generatedOffsetsEntry = ""
        saveCalibrationState()
    }

    func setAllTemplateFieldsConfirmed(_ confirmed: Bool) {
        let candidateIDs = Set(templateFields.filter(\.candidate).map(\.id))
        if confirmed {
            guard templateFields.count == 17, candidateIDs.count == 17 else { return }
            confirmedTemplateFieldIDs.formUnion(candidateIDs)
        } else {
            confirmedTemplateFieldIDs.subtract(candidateIDs)
        }
        generatedOffsetsEntry = ""
        saveCalibrationState()
    }

    func generateOffsetsEntry() {
        guard templateReadyForGeneration, let version = rekordboxVersion else {
            scannerMessage = "Generation is blocked: all 17 live fields must be plausible and explicitly confirmed."
            return
        }
        func path(_ field: String, _ deck: Int) -> String? {
            templateFields.first { $0.field == field && $0.deck == deck }?.path
        }
        guard let master = path("master_index", 0) else {
            scannerMessage = "Generation failed: the Master deck index path is missing."
            return
        }
        var lines = [version, "# Master deck 0-3 byte", master, ""]
        for deck in 1...4 {
            guard let bpm = path("current_bpm", deck),
                  let position = path("sample_position", deck),
                  let track = path("track_info", deck),
                  let anlz = path("anlz_path", deck) else {
                scannerMessage = "Generation failed: Deck \(deck) does not contain every required path."
                return
            }
            lines.append(deck == 1 ? "# Deck 1 BPM float" : "# Deck \(deck)")
            lines.append(bpm)
            if deck == 1 { lines.append("# Deck 1 Sample position") }
            lines.append(position)
            if deck == 1 { lines.append("# Deck 1 Track info (Title:)") }
            lines.append(track)
            if deck == 1 { lines.append("# Deck 1 ANLZ .DAT path (beatgrid data)") }
            lines.append(anlz)
            lines.append("")
        }
        // The existing parser closes an entry after two empty rows. Because
        // String.lines() omits the final terminator, three trailing newlines
        // are required for the last generated entry to be parsed as complete.
        generatedOffsetsEntry = lines.joined(separator: "\n") + "\n\n"
        scannerMessage = "The offsets-macos entry for Rekordbox \(version) was generated from 17 confirmed live paths. Review it, then export the complete file."
        saveCalibrationState()
    }

    func exportGeneratedOffsetsFile() {
        guard !generatedOffsetsEntry.isEmpty, let version = rekordboxVersion else {
            scannerMessage = "Generate and review the offsets entry before exporting it."
            return
        }
        let sourceURL = projectDirectory.appendingPathComponent("data/offsets-macos")
        guard var contents = try? String(contentsOf: sourceURL, encoding: .utf8) else {
            scannerMessage = "The source offsets-macos file could not be read."
            return
        }
        let versionExists = contents.components(separatedBy: .newlines)
            .contains { $0.trimmingCharacters(in: .whitespaces) == version }
        guard !versionExists else {
            scannerMessage = "Rekordbox \(version) already exists in offsets-macos; no duplicate was exported."
            return
        }
        while !contents.hasSuffix("\n\n\n") { contents += "\n" }
        contents += generatedOffsetsEntry
        let panel = NSSavePanel()
        panel.title = "Export the completed offsets-macos file"
        panel.nameFieldStringValue = "offsets-macos"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        do {
            try contents.write(to: destination, atomically: true, encoding: .utf8)
            scannerMessage = "Complete offsets-macos file exported to \(destination.path). The original file was not modified."
        } catch {
            scannerMessage = "Export failed: \(error.localizedDescription)"
        }
    }

    func installGeneratedOffsetsFile() {
        guard !generatedOffsetsEntry.isEmpty, let version = rekordboxVersion else {
            scannerMessage = "Generate and review the offsets entry before installing it."
            return
        }
        let offsetsURL = projectDirectory.appendingPathComponent("data/offsets-macos")
        guard var contents = try? String(contentsOf: offsetsURL, encoding: .utf8) else {
            scannerMessage = "The active offsets-macos file could not be read at \(offsetsURL.path)."
            return
        }
        let versionExists = contents.components(separatedBy: .newlines)
            .contains { $0.trimmingCharacters(in: .whitespaces) == version }
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let backupURL = offsetsURL.deletingLastPathComponent()
            .appendingPathComponent("offsets-macos.backup-\(formatter.string(from: Date()))")
        do {
            try FileManager.default.copyItem(at: offsetsURL, to: backupURL)
            if versionExists {
                contents = replacingOffsetsEntry(in: contents, version: version, with: generatedOffsetsEntry)
            } else {
                while !contents.hasSuffix("\n\n\n") { contents += "\n" }
                contents += generatedOffsetsEntry
            }
            try contents.write(to: offsetsURL, atomically: true, encoding: .utf8)
            isRekordboxVersionSupported = true
            scannerMessage = "Rekordbox \(version) was \(versionExists ? "updated" : "installed") in \(offsetsURL.path). Backup: \(backupURL.path)."
        } catch {
            scannerMessage = "Offsets installation failed; the active file was not intentionally replaced: \(error.localizedDescription)"
        }
    }

    private func replacingOffsetsEntry(in contents: String, version: String, with entry: String) -> String {
        let lines = contents.components(separatedBy: .newlines)
        guard let start = lines.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == version }) else {
            return contents
        }
        func isVersionHeader(_ line: String) -> Bool {
            let parts = line.trimmingCharacters(in: .whitespaces).split(separator: ".")
            return parts.count == 3 && parts.allSatisfy { Int($0) != nil }
        }
        let end = lines.indices.dropFirst(start + 1).first(where: { isVersionHeader(lines[$0]) }) ?? lines.endIndex
        let prefix = lines[..<start].joined(separator: "\n").trimmingCharacters(in: .newlines)
        let replacement = entry.trimmingCharacters(in: .newlines)
        let suffix = end < lines.endIndex
            ? lines[end...].joined(separator: "\n").trimmingCharacters(in: .newlines)
            : ""
        var sections = [String]()
        if !prefix.isEmpty { sections.append(prefix) }
        sections.append(replacement)
        if !suffix.isEmpty { sections.append(suffix) }
        return sections.joined(separator: "\n\n\n") + "\n\n\n"
    }

    func scanBlindDeckBPM(deck: Int, valueText: String, toleranceText: String, initial: Bool) {
        guard !isScanningMemory, blindDeckBPMCandidates.indices.contains(deck) else { return }
        let value = valueText.replacingOccurrences(of: ",", with: ".")
        guard Float(value) != nil else {
            scannerMessage = "Enter a valid BPM for Deck \(deck + 1)."
            return
        }
        let tolerance = String(max(abs(Float(toleranceText.replacingOccurrences(of: ",", with: ".")) ?? 0.01), 0.01))
        let previous = blindDeckBPMCandidates[deck]
        guard initial || !previous.isEmpty else {
            scannerMessage = "Capture the initial Deck \(deck + 1) BPM before filtering it."
            return
        }
        let task = Process()
        let pipe = Pipe()
        task.executableURL = engineURL
        task.currentDirectoryURL = projectDirectory
        task.arguments = initial
            ? ["--scan-f32", value, tolerance, "all"]
            : ["--check-f32-addresses", value, tolerance] + previous
        task.standardOutput = pipe
        task.standardError = pipe
        task.terminationHandler = { [weak self] task in
            let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            Task { @MainActor in
                guard let self else { return }
                self.isScanningMemory = false
                guard task.terminationStatus == 0 else {
                    self.scannerMessage = output.isEmpty ? "Deck \(deck + 1) BPM scan failed." : output
                    return
                }
                let addresses = output.components(separatedBy: .newlines).compactMap { line -> String? in
                    let fields = line.components(separatedBy: "\t")
                    return fields.count > 1 && fields[0] == "RKBX_MATCH" ? fields[1] : nil
                }
                self.blindDeckBPMCandidates[deck] = initial
                    ? Array(Set(addresses)).sorted()
                    : Array(Set(addresses).intersection(previous)).sorted()
                self.blindDeckBPMCaptured[deck] = true
                if initial {
                    self.blindDeckPositionMoving[deck] = false
                    self.blindDeckPositionPaused[deck] = false
                }
                self.scannerMessage = initial
                    ? "Deck \(deck + 1) initial Float scan captured \(self.blindDeckBPMCandidates[deck].count) candidate(s). Move only this deck’s pitch, then filter the retained addresses."
                    : "Deck \(deck + 1) filtering retained \(self.blindDeckBPMCandidates[deck].count) candidate(s). Repeat with another distinct pitch if several synchronized copies remain."
                self.saveCalibrationState()
            }
        }
        do {
            try task.run()
            isScanningMemory = true
            scannerMessage = initial
                ? "Scanning all readable Float values for Deck \(deck + 1)…"
                : "Filtering Deck \(deck + 1) retained addresses…"
        } catch {
            scannerMessage = "Unable to start Deck \(deck + 1) BPM scan: \(error.localizedDescription)"
        }
    }

    func scanInitialBPMBatch(values: [String], masterDeck: Int, toleranceText: String) {
        guard !isScanningMemory, values.count == 4, (0..<4).contains(masterDeck) else { return }
        let normalized = values.map { $0.replacingOccurrences(of: ",", with: ".") }
        guard normalized.allSatisfy({ Float($0) != nil }) else {
            scannerMessage = "Enter one valid BPM value for every deck before starting the scan."
            return
        }
        let tolerance = String(max(abs(Float(toleranceText.replacingOccurrences(of: ",", with: ".")) ?? 0.01), 0.01))
        let task = Process()
        let pipe = Pipe()
        task.executableURL = engineURL
        task.currentDirectoryURL = projectDirectory
        task.arguments = ["--scan-f32-batch", tolerance] + normalized
        task.standardOutput = pipe
        task.standardError = pipe
        task.terminationHandler = { [weak self] task in
            let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            Task { @MainActor in
                guard let self else { return }
                self.isScanningMemory = false
                guard task.terminationStatus == 0 else {
                    self.scannerMessage = output.isEmpty ? "The combined BPM scan failed." : output
                    return
                }
                var addresses = Array(repeating: Set<String>(), count: 4)
                for line in output.components(separatedBy: .newlines) where line.hasPrefix("RKBX_BATCH_MATCH\t") {
                    let attributes = Dictionary(uniqueKeysWithValues: line.components(separatedBy: "\t").dropFirst().compactMap { item -> (String, String)? in
                        let parts = item.split(separator: "=", maxSplits: 1).map(String.init)
                        return parts.count == 2 ? (parts[0], parts[1]) : nil
                    })
                    if let deck = Int(attributes["deck"] ?? ""), (1...4).contains(deck), let address = attributes["address"] {
                        addresses[deck - 1].insert(address)
                    }
                }
                for deck in 0..<4 {
                    self.blindDeckBPMCandidates[deck] = addresses[deck].sorted()
                    self.blindDeckBPMCaptured[deck] = true
                    self.blindDeckPositionMoving[deck] = false
                    self.blindDeckPositionPaused[deck] = false
                }
                let masterCandidates = addresses[masterDeck]
                self.deck1InitialAddresses = masterCandidates
                self.deck1CandidateAddresses = masterCandidates
                self.deck1InitialCandidateCount = masterCandidates.count
                self.deck1CandidateCount = masterCandidates.count
                self.deck1InitialCaptured = true
                self.deck1BPMFiltered = false
                self.scannerMessage = "Combined initial scan complete: Master BPM and all four deck BPM candidate sets were captured in one operation."
                self.saveCalibrationState()
            }
        }
        do {
            try task.run()
            isScanningMemory = true
            scannerMessage = "Scanning the Master BPM and all four deck BPM values in one operation…"
        } catch {
            scannerMessage = "Unable to start the combined BPM scan: \(error.localizedDescription)"
        }
    }

    func observeBlindDeckPosition(deck: Int, shouldMove: Bool) {
        guard !isScanningMemory, blindDeckBPMCandidates.indices.contains(deck) else { return }
        let candidates = blindDeckBPMCandidates[deck]
        guard !candidates.isEmpty else {
            scannerMessage = "Deck \(deck + 1) needs retained BPM candidates before position observation."
            return
        }
        let task = Process()
        let pipe = Pipe()
        task.executableURL = engineURL
        task.currentDirectoryURL = projectDirectory
        task.arguments = ["--check-sample-motion"] + candidates
        task.standardOutput = pipe
        task.standardError = pipe
        task.terminationHandler = { [weak self] task in
            let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            Task { @MainActor in
                guard let self else { return }
                self.isScanningMemory = false
                guard task.terminationStatus == 0 else {
                    self.scannerMessage = output.isEmpty ? "Deck \(deck + 1) position observation failed." : output
                    return
                }
                let retained = output.components(separatedBy: .newlines).compactMap { line -> String? in
                    let fields = line.components(separatedBy: "\t")
                    guard fields.count >= 6, fields[0] == "RKBX_MOTION",
                          let before = Int64(fields[3]), let after = Int64(fields[4]),
                          before >= 0, after >= 0, let delta = Int64(fields[5]) else { return nil }
                    // Int64.min cannot be represented as a positive Int64;
                    // abs(Int64.min) traps at runtime. `magnitude` is UInt64
                    // and safely covers the complete signed range.
                    let magnitude = delta.magnitude
                    let matches = shouldMove ? magnitude > 1_000 : magnitude <= 100
                    return matches ? fields[1] : nil
                }
                guard !retained.isEmpty else {
                    self.scannerMessage = shouldMove
                        ? "Deck \(deck + 1): no associated position moved. Keep only this deck playing and try again."
                        : "Deck \(deck + 1): no associated position stayed still. Pause this deck and try again."
                    return
                }
                self.blindDeckBPMCandidates[deck] = Array(Set(retained)).sorted()
                if shouldMove { self.blindDeckPositionMoving[deck] = true }
                else { self.blindDeckPositionPaused[deck] = true }
                self.scannerMessage = "Deck \(deck + 1): position \(shouldMove ? "movement" : "pause") confirmed for \(retained.count) structure candidate(s)."
                self.saveCalibrationState()
            }
        }
        do {
            try task.run()
            isScanningMemory = true
            scannerMessage = shouldMove
                ? "Observing Deck \(deck + 1) position while it plays…"
                : "Confirming that Deck \(deck + 1) position remains stable while paused…"
        } catch {
            scannerMessage = "Unable to start Deck \(deck + 1) position observation: \(error.localizedDescription)"
        }
    }

    func resolveCommonDeckRoot() {
        guard !isScanningMemory, blindDeckBPMCandidates.count == 4,
              blindDeckBPMCandidates.allSatisfy({ !$0.isEmpty }) else {
            scannerMessage = "Every deck needs retained BPM addresses before resolving the common structure."
            return
        }
        let task = Process()
        let pipe = Pipe()
        task.executableURL = engineURL
        task.currentDirectoryURL = projectDirectory
        task.arguments = ["--resolve-common-deck-root"] + blindDeckBPMCandidates[0]
            + ["--deck2"] + blindDeckBPMCandidates[1]
            + ["--deck3"] + blindDeckBPMCandidates[2]
            + ["--deck4"] + blindDeckBPMCandidates[3]
        task.standardOutput = pipe
        task.standardError = pipe
        task.terminationHandler = { [weak self] task in
            let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            Task { @MainActor in
                guard let self else { return }
                self.isScanningMemory = false
                guard task.terminationStatus == 0 else {
                    self.scannerMessage = output.isEmpty ? "Common deck-root resolution failed." : output
                    return
                }
                let rows = output.components(separatedBy: .newlines).filter { $0.hasPrefix("RKBX_COMMON_ROOT\t") }
                self.commonDeckRoots = rows
                let rootFields = rows.count == 1 ? rows[0].components(separatedBy: "\t") : []
                self.selectedCommonDeckRoot = rootFields.count > 1 ? rootFields[1] : ""
                if rows.count == 1 {
                    let attributes = Dictionary(uniqueKeysWithValues: rows[0].components(separatedBy: "\t").dropFirst(2).compactMap { item -> (String, String)? in
                        let parts = item.split(separator: "=", maxSplits: 1).map(String.init)
                        return parts.count == 2 ? (parts[0], parts[1]) : nil
                    })
                    for deck in 0..<4 {
                        if let address = attributes["deck\(deck + 1)"] { self.blindDeckBPMCandidates[deck] = [address] }
                    }
                }
                self.commonDeckRootValidationCount = 0
                self.scannerMessage = rows.count == 1
                    ? "One common deck root was resolved and reproduces all four retained BPM addresses."
                    : "Common-root resolution produced \(rows.count) candidates. Change Deck 1 pitch and refine again."
                self.saveCalibrationState()
            }
        }
        do {
            try task.run()
            isScanningMemory = true
            scannerMessage = "Resolving one common deck root with selectors 0, 8, 10 and 18…"
        } catch {
            scannerMessage = "Unable to start common-root resolution: \(error.localizedDescription)"
        }
    }

    func validateCommonDeckRoot(bpmTexts: [String], toleranceText: String) {
        guard !isScanningMemory, !selectedCommonDeckRoot.isEmpty, bpmTexts.count == 4 else { return }
        let values = bpmTexts.map { $0.replacingOccurrences(of: ",", with: ".") }
        guard values.allSatisfy({ Float($0) != nil }) else {
            scannerMessage = "Enter the four BPM values currently displayed after restarting Rekordbox."
            return
        }
        let tolerance = String(max(abs(Float(toleranceText.replacingOccurrences(of: ",", with: ".")) ?? 0.01), 0.01))
        let task = Process()
        let pipe = Pipe()
        task.executableURL = engineURL
        task.currentDirectoryURL = projectDirectory
        task.arguments = ["--validate-common-deck-root", selectedCommonDeckRoot] + values + [tolerance]
        task.standardOutput = pipe
        task.standardError = pipe
        task.terminationHandler = { [weak self] task in
            let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            Task { @MainActor in
                guard let self else { return }
                self.isScanningMemory = false
                let rows = output.components(separatedBy: .newlines).filter { $0.hasPrefix("RKBX_COMMON_DECK\t") }
                self.commonDeckLiveValues = Array(repeating: "", count: 4)
                for row in rows {
                    let attributes = Dictionary(uniqueKeysWithValues: row.components(separatedBy: "\t").dropFirst().compactMap { item -> (String, String)? in
                        let parts = item.split(separator: "=", maxSplits: 1).map(String.init)
                        return parts.count == 2 ? (parts[0], parts[1]) : nil
                    })
                    if let deck = Int(attributes["deck"] ?? ""), (1...4).contains(deck) {
                        self.commonDeckLiveValues[deck - 1] = attributes["value"] ?? ""
                    }
                }
                guard task.terminationStatus == 0 else {
                    self.scannerMessage = output.isEmpty ? "The common deck root did not survive this restart." : output
                    return
                }
                self.commonDeckRootValidationCount += 1
                self.scannerMessage = "Common deck root confirmed after restart for all four distinct BPM values (validation \(self.commonDeckRootValidationCount))."
                self.saveCalibrationState()
            }
        }
        do {
            try task.run()
            isScanningMemory = true
            scannerMessage = "Reading all four decks from \(selectedCommonDeckRoot) after restart…"
        } catch {
            scannerMessage = "Unable to validate the common deck root: \(error.localizedDescription)"
        }
    }

    func configuredBPMAddress(for deck: Int) -> String? {
        guard knownLayoutResults.indices.contains(deck) else { return nil }
        return knownLayoutResults[deck].components(separatedBy: "\t")
            .first(where: { $0.hasPrefix("bpm_address=") })
            .map { String($0.dropFirst("bpm_address=".count)) }
    }

    private func consumePointerMonitorOutput(_ chunk: String) {
        pointerMonitorRemainder += chunk
        let lines = pointerMonitorRemainder.components(separatedBy: "\n")
        pointerMonitorRemainder = lines.last ?? ""
        for line in lines.dropLast() where line.hasPrefix("RKBX_LIVE_POINTER\t") {
            let fields = line.components(separatedBy: "\t")
            guard fields.count >= 5 else { continue }
            rustBestPointerPath = "\(fields[1])\t\(fields[2])"
            rustLivePointerAddress = fields[3]
            rustLivePointerValue = fields[4]
            let attributes = Dictionary(uniqueKeysWithValues: fields.dropFirst(5).compactMap { field -> (String, String)? in
                let parts = field.split(separator: "=", maxSplits: 1).map(String.init)
                return parts.count == 2 ? (parts[0], parts[1]) : nil
            })
            configuredMasterDeck = attributes["ref_deck"] ?? ""
            configuredMasterBPMAddress = attributes["ref_address"] ?? ""
            configuredMasterBPMValue = attributes["ref_value"] ?? ""
            discoveredPathMatchesConfiguration = attributes["ref_match"] == "true"
            if discoveredPathMatchesConfiguration, let value = Float(configuredMasterBPMValue) {
                diagnosticAgreementValues.insert(String(format: "%.2f", value))
                diagnosticAgreementValueCount = diagnosticAgreementValues.count
            }
        }
    }

    private func runPointerFileOperation(
        arguments: [String],
        initialMessage: String,
        completion: @escaping @MainActor (String) -> Void
    ) {
        let task = Process()
        let pipe = Pipe()
        task.executableURL = engineURL
        task.currentDirectoryURL = projectDirectory
        task.arguments = arguments
        task.standardOutput = pipe
        task.standardError = pipe
        pointerScanProgress = ""
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }
            let update = String(decoding: data, as: UTF8.self)
            Task { @MainActor in
                guard let self else { return }
                self.pointerScanProgress += update
                if let stage = update.components(separatedBy: .newlines)
                    .last(where: { $0.hasPrefix("RKBX_TRACKINFO_FORWARD_STAGE\t") }) {
                    let depth = Self.integerField("depth", in: stage) ?? 0
                    let states = Self.integerField("states", in: stage) ?? 0
                    let candidates = Self.integerField("deck1_candidates", in: stage) ?? 0
                    self.scannerMessage = "TrackInfo discovery — depth \(depth) of 5, \(states) branches queued, \(candidates) Deck 1 candidate(s) found."
                } else if let stage = update.components(separatedBy: .newlines)
                    .last(where: { $0.hasPrefix("RKBX_POINTER_STAGE\t") }) {
                    let depth = Self.integerField("depth", in: stage) ?? 0
                    let targets = Self.integerField("targets", in: stage) ?? 0
                    let references = Self.integerField("references", in: stage) ?? 0
                    self.scannerMessage = "Saving the complete pointer list — level \(depth) of 4, \(targets) target(s), \(references) reference(s) found."
                }
            }
        }
        task.terminationHandler = { [weak self] task in
            pipe.fileHandleForReading.readabilityHandler = nil
            let tail = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            Task { @MainActor in
                guard let self else { return }
                self.isScanningMemory = false
                self.pointerScanProcess = nil
                let output = (self.pointerScanProgress + tail).trimmingCharacters(in: .whitespacesAndNewlines)
                if task.terminationStatus == 0 { completion(output) }
                else { self.scannerMessage = output.isEmpty ? "The pointer operation failed." : output }
            }
        }
        do {
            try task.run()
            pointerScanProcess = task
            isScanningMemory = true
            scannerMessage = initialMessage
        } catch {
            scannerMessage = "Unable to start the pointer operation: \(error.localizedDescription)"
        }
    }

    private static func integerField(_ name: String, in line: String) -> Int? {
        line.split(separator: "\t")
            .first(where: { $0.hasPrefix("\(name)=") })
            .flatMap { Int($0.dropFirst(name.count + 1)) }
    }

    private static func pointerCount(in path: String) -> Int {
        guard let text = try? String(contentsOfFile: path, encoding: .utf8),
              let complete = text.components(separatedBy: .newlines)
                .last(where: { $0.hasPrefix("COMPLETE\t") }) else { return 0 }
        return integerField("paths", in: complete) ?? 0
    }

    func correlatePlayback(deck: Int) {
        guard !isScanningMemory else { return }
        let candidates = deck == 1 ? deck1CandidateAddresses : deck2CandidateAddresses
        guard !candidates.isEmpty else {
            scannerMessage = "Deck \(deck) has no BPM candidates to correlate."
            return
        }
        let task = Process()
        let pipe = Pipe()
        task.executableURL = engineURL
        task.currentDirectoryURL = projectDirectory
        task.arguments = ["--check-sample-motion"] + candidates.sorted()
        task.standardOutput = pipe
        task.standardError = pipe
        task.terminationHandler = { [weak self] task in
            let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            Task { @MainActor in
                self?.isScanningMemory = false
                guard task.terminationStatus == 0 else {
                    self?.scannerMessage = output.isEmpty ? "Playback correlation failed." : output
                    return
                }
                let moving = Set(output.components(separatedBy: .newlines).compactMap { line -> String? in
                    let fields = line.components(separatedBy: "\t")
                    guard fields.count >= 6, fields[0] == "RKBX_MOTION",
                          let before = Int64(fields[3]), let after = Int64(fields[4]),
                          before >= 0, after >= 0,
                          let delta = Int64(fields[5]), delta.magnitude > 1_000 else { return nil }
                    return fields[1]
                })
                let retained = candidates.intersection(moving)
                guard !retained.isEmpty else {
                    self?.scannerMessage = "No candidate had a moving sample counter. Keep Deck \(deck) playing and try again; the previous candidates were preserved."
                    return
                }
                if deck == 1 {
                    self?.deck1CandidateAddresses = retained
                    self?.deck1CandidateCount = retained.count
                    self?.deck1Verified = retained.count == 1
                    if let address = retained.first, retained.count == 1 {
                        self?.deck1ConfirmedAddress = address
                        self?.deck1ConfirmedValue = self?.deck1LastBPM ?? ""
                    }
                } else {
                    self?.deck2CandidateAddresses = retained
                    self?.deck2CandidateCount = retained.count
                    self?.deck2Verified = retained.count == 1
                    if let address = retained.first, retained.count == 1 {
                        self?.deck2ConfirmedAddress = address
                        self?.deck2ConfirmedValue = self?.deck2LastBPM ?? ""
                    }
                }
                self?.scannerMessage = retained.count == 1
                    ? "Deck \(deck) playback correlation found one timing-structure candidate."
                    : "Deck \(deck) playback correlation retained \(retained.count) moving candidates."
                self?.saveCalibrationState()
            }
        }
        do {
            try task.run()
            isScanningMemory = true
            scannerMessage = "Observing Deck \(deck) sample-position movement for 0.4 seconds…"
        } catch {
            scannerMessage = "Unable to start playback correlation: \(error.localizedDescription)"
        }
    }

    func resolveDeckPointerPair(useInitialCandidates: Bool = false) {
        let deck1Inputs = useInitialCandidates ? deck1InitialAddresses : deck1CandidateAddresses
        let deck2Inputs = useInitialCandidates ? deck2InitialAddresses : deck2CandidateAddresses
        guard !isScanningMemory, !deck1Inputs.isEmpty, !deck2Inputs.isEmpty else {
            scannerMessage = "Pointer resolution needs retained candidates for both decks."
            return
        }
        let task = Process()
        let pipe = Pipe()
        task.executableURL = engineURL
        task.currentDirectoryURL = projectDirectory
        task.arguments = ["--resolve-deck-bpm-pair"] + deck1Inputs.sorted()
            + ["--deck2"] + deck2Inputs.sorted()
        task.standardOutput = pipe
        task.standardError = pipe
        task.terminationHandler = { [weak self] task in
            let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            Task { @MainActor in
                self?.isScanningMemory = false
                let rows = output.components(separatedBy: .newlines).compactMap { line -> [String]? in
                    let fields = line.components(separatedBy: "\t")
                    return fields.count >= 6 && fields[0] == "RKBX_STABLE_PAIR" ? fields : nil
                }
                let resolved = Set(rows.map { $0[1] })
                guard resolved.count == 1, let address = resolved.first, let row = rows.first else {
                    self?.canRetryBroadPointerSearch = !useInitialCandidates
                    self?.scannerMessage = output.isEmpty
                        ? "No shared structure was found among the currently displayed candidates."
                        : "Pointer resolution did not find one unique structure among the displayed candidates.\n\(output)"
                    return
                }
                self?.canRetryBroadPointerSearch = false
                self?.deck1CandidateAddresses = [address]
                self?.deck1CandidateCount = 1
                self?.deck1Verified = true
                self?.deck1ConfirmedAddress = address
                self?.deck1ConfirmedValue = self?.deck1LastBPM ?? ""
                self?.stableRootOffset = row[3]
                self?.deck1TrackPreview = row[4]
                self?.deck2TrackPreview = row[5]
                self?.scannerMessage = "A stable module-relative root and both track metadata branches were resolved."
                self?.saveCalibrationState()
            }
        }
        do {
            try task.run()
            isScanningMemory = true
            canRetryBroadPointerSearch = false
            scannerResults = []
            scannerMessage = "Resolving \(deck1Inputs.count) Deck 1 × \(deck2Inputs.count) Deck 2 candidate pair(s)…"
        } catch {
            scannerMessage = "Unable to start pointer resolution: \(error.localizedDescription)"
        }
    }

    func scanPointerPaths(deck: Int) {
        guard !isScanningMemory else { return }
        let candidates = deck == 1 ? deck1CandidateAddresses : deck2CandidateAddresses
        guard candidates.count == 1, let address = candidates.first else {
            scannerMessage = "Pointer scan requires exactly one retained BPM address for Deck \(deck)."
            return
        }
        let task = Process()
        let pipe = Pipe()
        task.executableURL = engineURL
        task.currentDirectoryURL = projectDirectory
        task.arguments = ["--pointer-scan", address, "1000", "4"]
        task.standardOutput = pipe
        task.standardError = pipe
        pointerScanProgress = ""
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }
            let update = String(decoding: data, as: UTF8.self)
            Task { @MainActor in
                self?.pointerScanProgress += update
                if let stage = update.components(separatedBy: .newlines)
                    .last(where: { $0.hasPrefix("RKBX_POINTER_STAGE") }) {
                    self?.scannerMessage = stage
                }
            }
        }
        task.terminationHandler = { [weak self] task in
            pipe.fileHandleForReading.readabilityHandler = nil
            let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            Task { @MainActor in
                self?.isScanningMemory = false
                self?.pointerScanProcess = nil
                let completeOutput = ((self?.pointerScanProgress ?? "") + output)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let paths = completeOutput.components(separatedBy: .newlines)
                    .filter { $0.hasPrefix("RKBX_POINTER_PATH\t") }
                if deck == 1 { self?.deck1PointerPaths = paths }
                else { self?.deck2PointerPaths = paths }
                self?.scannerResults = []
                self?.scannerMessage = task.terminationStatus == 0
                    ? "Deck \(deck) pointer scan complete: \(paths.count) module-relative path(s).\n\(completeOutput)"
                    : (completeOutput.isEmpty ? "Deck \(deck) pointer scan failed." : completeOutput)
                self?.saveCalibrationState()
            }
        }
        do {
            try task.run()
            pointerScanProcess = task
            isScanningMemory = true
            scannerResults = []
            scannerMessage = "Pointer-scanning Deck \(deck) from \(address), up to 4 levels…"
        } catch {
            scannerMessage = "Unable to start pointer scan: \(error.localizedDescription)"
        }
    }

    func cancelPointerScan() {
        guard let pointerScanProcess, pointerScanProcess.isRunning else { return }
        pointerScanProcess.terminate()
        scannerMessage = "Cancelling pointer scan…"
    }

    func validatePointerPaths(deck: Int, bpmText: String, toleranceText: String) {
        guard !isScanningMemory else { return }
        let paths = deck == 1 ? deck1PointerPaths : deck2PointerPaths
        let bpm = bpmText.replacingOccurrences(of: ",", with: ".")
        guard Float(bpm) != nil, !paths.isEmpty else {
            scannerMessage = "Enter the current Deck \(deck) BPM and ensure saved paths are available."
            return
        }
        let tolerance = String(max(abs(Float(toleranceText.replacingOccurrences(of: ",", with: ".")) ?? 0.01), 0.01))
        let task = Process()
        let pipe = Pipe()
        task.executableURL = engineURL
        task.currentDirectoryURL = projectDirectory
        task.arguments = ["--validate-pointer-paths", bpm, tolerance] + paths
        task.standardOutput = pipe
        task.standardError = pipe
        task.terminationHandler = { [weak self] task in
            let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            Task { @MainActor in
                self?.isScanningMemory = false
                let valid = output.components(separatedBy: .newlines).compactMap { line -> String? in
                    let fields = line.components(separatedBy: "\t")
                    guard fields.count >= 5, fields[0] == "RKBX_VALID_PATH" else { return nil }
                    return "RKBX_POINTER_PATH\t\(fields[1])\t\(fields[2])"
                }
                if !valid.isEmpty {
                    if deck == 1 { self?.deck1PointerPaths = valid }
                    else { self?.deck2PointerPaths = valid }
                }
                self?.pointerPathsNeedRestartValidation = valid.isEmpty
                self?.scannerMessage = task.terminationStatus == 0
                    ? (valid.isEmpty
                        ? "Deck \(deck): none of the \(paths.count) sampled paths survived. The saved list was preserved; a broader on-disk pointer scan is required."
                        : "Deck \(deck) restart validation retained \(valid.count) of \(paths.count) path(s).")
                    : (output.isEmpty ? "Pointer-path validation failed." : output)
                self?.saveCalibrationState()
            }
        }
        do {
            try task.run()
            isScanningMemory = true
            scannerMessage = "Validating \(paths.count) saved Deck \(deck) path(s) against BPM \(bpm)…"
        } catch {
            scannerMessage = "Unable to start pointer validation: \(error.localizedDescription)"
        }
    }

    func refreshRekordboxStatus() {
        let fm = FileManager.default
        let candidates = [
            "/Applications/rekordbox 7/rekordbox.app",
            "/Applications/rekordbox 6/rekordbox.app",
            "/Applications/rekordbox.app"
        ]
        guard let path = candidates.first(where: { fm.fileExists(atPath: $0) }) else {
            rekordboxPath = nil
            rekordboxVersion = nil
            isRekordboxVersionSupported = false
            hasRekordboxMemoryAccess = false
            isRekordboxSignatureValid = false
            isRekordboxRunning = false
            memoryAccessDetail = "Rekordbox was not found."
            return
        }

        rekordboxPath = path
        isRekordboxRunning = !NSRunningApplication.runningApplications(withBundleIdentifier: "com.pioneerdj.rekordboxdj").isEmpty || {
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
            task.arguments = ["-x", "rekordbox"]
            try? task.run()
            task.waitUntilExit()
            return task.terminationStatus == 0
        }()
        let rawVersion = Bundle(url: URL(fileURLWithPath: path))?
            .object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        rekordboxVersion = rawVersion.map {
            $0.split(separator: ".").prefix(3).joined(separator: ".")
        }

        let offsetsURL = projectDirectory.appendingPathComponent("data/offsets-macos")
        let supportedVersions = (try? String(contentsOf: offsetsURL, encoding: .utf8))?
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { line in
                let parts = line.split(separator: ".")
                return parts.count == 3 && parts.allSatisfy { Int($0) != nil }
            } ?? []
        isRekordboxVersionSupported = rekordboxVersion.map(supportedVersions.contains) ?? false

        let verification = Process()
        verification.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        verification.arguments = ["--verify", "--deep", "--strict", path]
        verification.standardOutput = FileHandle.nullDevice
        verification.standardError = FileHandle.nullDevice
        do {
            try verification.run()
            verification.waitUntilExit()
            isRekordboxSignatureValid = verification.terminationStatus == 0
        } catch {
            isRekordboxSignatureValid = false
        }

        let task = Process()
        let pipe = Pipe()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        task.arguments = ["-d", "--entitlements", "-", path]
        task.standardOutput = pipe
        task.standardError = pipe
        do {
            try task.run()
            task.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let output = String(decoding: data, as: UTF8.self)
            let entitlementSection = output.components(separatedBy: "[Key] com.apple.security.get-task-allow").dropFirst().first?
                .components(separatedBy: "[Key]").first ?? ""
            let entitlementDetected = task.terminationStatus == 0 &&
                (entitlementSection.contains("[Bool] true") || entitlementSection.contains("<true/>"))
            hasRekordboxMemoryAccess = entitlementDetected
        } catch {
            hasRekordboxMemoryAccess = false
        }

        if isRekordboxRunning {
            probeMemoryAccess()
        } else if hasRekordboxMemoryAccess {
            memoryAccessDetail = "get-task-allow is present. Launch Rekordbox to verify access."
        } else {
            memoryAccessDetail = "Memory access has not been verified."
        }
    }

    private var engineURL: URL {
        let releaseBinary = projectDirectory.appendingPathComponent("target/release/rkbx-link-ui")
        let debugBinary = projectDirectory.appendingPathComponent("target/debug/rkbx-link-ui")
        let bundledBinary = projectDirectory.appendingPathComponent("rkbx-link-ui")
        let legacyBinary = projectDirectory.appendingPathComponent("rkbx_link")
        if FileManager.default.isExecutableFile(atPath: bundledBinary.path) { return bundledBinary }
        if FileManager.default.isExecutableFile(atPath: releaseBinary.path) { return releaseBinary }
        if FileManager.default.isExecutableFile(atPath: debugBinary.path) { return debugBinary }
        return legacyBinary
    }

    private func probeMemoryAccess() {
        let executable = engineURL
        guard FileManager.default.isExecutableFile(atPath: executable.path) else {
            memoryAccessDetail = "The engine is unavailable for the memory-access test."
            return
        }
        let task = Process()
        let pipe = Pipe()
        task.executableURL = executable
        task.arguments = ["--probe-memory-access"]
        task.standardOutput = pipe
        task.standardError = pipe
        do {
            try task.run()
            task.waitUntilExit()
            let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            hasRekordboxMemoryAccess = task.terminationStatus == 0
            memoryAccessDetail = hasRekordboxMemoryAccess
                ? "A live task_for_pid test succeeded; memory access is ready."
                : (output.isEmpty ? "The live memory-access test failed." : output)
        } catch {
            hasRekordboxMemoryAccess = false
            memoryAccessDetail = "Unable to run the memory-access test: \(error.localizedDescription)"
        }
    }

    func resignRekordbox() {
        guard let rekordboxPath, !isSigningRekordbox else { return }
        refreshRekordboxStatus()
        guard !isRekordboxRunning else {
            signingMessage = "Quit Rekordbox before continuing."
            return
        }

        beginResigningRekordbox(path: rekordboxPath)
    }

    private func beginResigningRekordbox(path rekordboxPath: String) {
        let developmentScript = projectDirectory.appendingPathComponent("resign_rekordbox.sh")
        let bundledScript = Bundle.main.resourceURL?.appendingPathComponent("tools/resign_rekordbox-original.sh")
        let scriptURL = FileManager.default.fileExists(atPath: developmentScript.path)
            ? developmentScript : bundledScript
        guard let scriptURL, FileManager.default.fileExists(atPath: scriptURL.path) else {
            signingMessage = "The signing helper could not be found."
            return
        }

        let workingDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("rkbx-resign-\(UUID().uuidString)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: workingDirectory, withIntermediateDirectories: false)
        } catch {
            signingMessage = "Unable to create the isolated signing directory: \(error.localizedDescription)"
            return
        }
        let completionURL = workingDirectory.appendingPathComponent("exit-status")
        let terminalTitle = "RKBX Link UI Re-sign \(UUID().uuidString)"
        func shellQuote(_ value: String) -> String {
            "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
        }
        let command = "cd \(shellQuote(workingDirectory.path)) && /bin/bash \(shellQuote(scriptURL.path)); status=$?; printf '%s' \"$status\" > \(shellQuote(completionURL.path)); exit \"$status\""
        let appleScriptCommand = command
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let appleScriptTitle = terminalTitle.replacingOccurrences(of: "\"", with: "\\\"")
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        task.arguments = [
            "-e", "tell application \"Terminal\" to activate",
            "-e", "tell application \"Terminal\" to set signingTab to do script \"\(appleScriptCommand)\"",
            "-e", "tell application \"Terminal\" to set custom title of signingTab to \"\(appleScriptTitle)\""
        ]
        do {
            signingWorkingDirectory = workingDirectory
            try task.run()
            signingProcess = task
            isSigningRekordbox = true
            signingMessage = "The original script is running in Terminal. Complete its prompts there; RKBX Link UI will detect when it finishes."
            scannerMessage = "Re-signing Rekordbox in Terminal. Complete the password prompt; this window will close automatically when the script finishes."
            monitorTerminalSigning(completionURL: completionURL, workingDirectory: workingDirectory, terminalTitle: terminalTitle)
        } catch {
            try? FileManager.default.removeItem(at: workingDirectory)
            signingWorkingDirectory = nil
            signingMessage = "Unable to open the signing script in Terminal: \(error.localizedDescription)"
        }
    }

    private func monitorTerminalSigning(completionURL: URL, workingDirectory: URL, terminalTitle: String) {
        Task { [weak self] in
            while !FileManager.default.fileExists(atPath: completionURL.path) {
                try? await Task.sleep(for: .milliseconds(500))
                guard self?.isSigningRekordbox == true else { return }
            }
            let status = (try? String(contentsOf: completionURL, encoding: .utf8))?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            self?.isSigningRekordbox = false
            self?.signingProcess = nil
            self?.signingWorkingDirectory = nil
            self?.closeSigningTerminalWindow(title: terminalTitle)
            try? FileManager.default.removeItem(at: workingDirectory)
            self?.signingMessage = status == "0"
                ? "Memory access enabled. Relaunch Rekordbox to continue."
                : "The signing script exited with code \(status ?? "unknown"). Review the Terminal output."
            self?.scannerMessage = self?.signingMessage ?? "The re-signing operation finished."
            self?.refreshRekordboxStatus()
        }
    }

    private func closeSigningTerminalWindow(title: String) {
        let escapedTitle = title.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let script = """
        tell application "Terminal"
            repeat with terminalWindow in windows
                try
                    if custom title of selected tab of terminalWindow is "\(escapedTitle)" then
                        close terminalWindow
                        exit repeat
                    end if
                end try
            end repeat
        end tell
        """
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        task.arguments = ["-e", script]
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        try? task.run()
    }

    private func consume(_ text: String) {
        stdoutRemainder += text
        var lines = stdoutRemainder.components(separatedBy: .newlines)
        stdoutRemainder = lines.removeLast()
        for line in lines where !line.isEmpty {
            if line.hasPrefix("[RKBX_OSC]\t") {
                consumeOSC(line)
            } else {
                appendLog(line)
            }
        }
    }

    private func consumeOSC(_ line: String) {
        let parts = line.components(separatedBy: "\t")
        guard parts.count >= 5 else { return }
        let address = parts[1]
        if let index = oscEvents.firstIndex(where: { $0.address == address }) {
            oscEvents[index].type = parts[2]
            oscEvents[index].value = parts[3]
            oscEvents[index].destination = parts[4]
            oscEvents[index].updatedAt = Date()
            oscEvents[index].count += 1
        } else {
            oscEvents.append(OSCEvent(address: address, type: parts[2], value: parts[3], destination: parts[4], updatedAt: Date(), count: 1))
            oscEvents.sort { $0.address < $1.address }
        }
    }

    private func appendLog(_ line: String) {
        logs.append(line)
        if logs.count > 4_000 { logs.removeFirst(logs.count - 4_000) }
    }
}

struct SidebarView: View {
    @Binding var selection: String?
    @EnvironmentObject var model: AppModel

    var body: some View {
        List(selection: $selection) {
            Label("Overview", systemImage: "gauge.with.dots.needle.67percent").tag("overview")
            Label("OSC Messages", systemImage: "wave.3.right").tag("osc")
            Label("Logs", systemImage: "text.alignleft").tag("logs")
            Label("Settings", systemImage: "gearshape").tag("settings")
            Label("Memory Offset Assistant", systemImage: "wand.and.stars").tag("setup")
        }
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: 8) {
                Circle().fill(model.isRunning ? .green : .secondary).frame(width: 9, height: 9)
                Text(model.status).font(.caption).lineLimit(1)
                Spacer()
            }
            .padding()
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var model: AppModel
    @State private var selection: String? = "overview"

    var body: some View {
        NavigationSplitView {
            SidebarView(selection: $selection)
        } detail: {
            switch selection {
            case "setup": SetupAssistantView()
            case "osc": OSCView()
            case "logs": LogView()
            case "settings": SettingsView()
            default: OverviewView(selection: $selection)
            }
        }
        .frame(minWidth: 920, minHeight: 600)
    }
}

struct OverviewView: View {
    @EnvironmentObject var model: AppModel
    @Binding var selection: String?
    @State private var isStartingEngine = false

    var body: some View {
        ScrollView {
        VStack(alignment: .leading, spacing: 22) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Rekordbox Link").font(.largeTitle.bold())
                    Text("Real-time synchronization and outputs").foregroundStyle(.secondary)
                }
                Spacer()
                HStack(spacing: 8) {
                    Button(model.isRunning ? "Stop" : "Start") {
                        if model.isRunning {
                            model.stop()
                        } else {
                            isStartingEngine = true
                            DispatchQueue.main.async {
                                model.start()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                                    isStartingEngine = false
                                }
                            }
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(model.isRunning ? .red : .accentColor)
                    .controlSize(.large)
                    .disabled(isStartingEngine || (!model.isRunning && model.rekordboxVersion != nil && !model.isRekordboxVersionSupported))
                    if isStartingEngine {
                        ProgressView().controlSize(.small).tint(.secondary)
                    }
                }
            }

            HStack(spacing: 14) {
                statusCard("Status", model.status, model.isRunning ? "checkmark.circle.fill" : "stop.circle", model.isRunning ? Color.green : Color.secondary)
                statusCard("OSC", model.boolBinding(for: "osc.enabled").wrappedValue ? "Enabled" : "Disabled", "wave.3.right", .blue)
                statusCard("Active addresses", "\(model.oscEvents.count)", "list.bullet.rectangle", .purple)
            }

            GroupBox("Rekordbox Detection") {
                HStack(spacing: 18) {
                    Image(systemName: rekordboxIcon)
                        .font(.title2)
                        .foregroundStyle(rekordboxColor)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(model.rekordboxVersion.map { "Rekordbox \($0)" } ?? "Rekordbox not found")
                            .font(.headline)
                        Text(rekordboxDetail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    Spacer()
                    Button("Refresh", action: model.refreshRekordboxStatus)
                }.padding(6)
            }

            networkConfiguration
        }
        .padding(28)
        }
    }

    private var networkConfiguration: some View {
        GroupBox("Network and OSC") {
            VStack(alignment: .leading, spacing: 14) {
                Text("Choose the local interface used to send OSC, then configure one or more destinations.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                HStack(alignment: .top, spacing: 28) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Local source address").font(.headline)
                        Text("The engine supports one active source interface.")
                            .font(.caption).foregroundStyle(.secondary)
                        ForEach(model.localNetworkAddresses) { item in
                            Toggle(isOn: sourceSelectionBinding(item.address)) {
                                HStack {
                                    Text(item.address).font(.system(.body, design: .monospaced))
                                    Text(item.interfaceName).foregroundStyle(.secondary)
                                }
                            }
                            .toggleStyle(.checkbox)
                        }
                        if !model.selectedOSCSourceAddress.isEmpty,
                           !model.localNetworkAddresses.contains(where: { $0.address == model.selectedOSCSourceAddress }) {
                            Toggle(isOn: .constant(true)) {
                                HStack {
                                    Text(model.selectedOSCSourceAddress).font(.system(.body, design: .monospaced))
                                    Text("Configured, currently unavailable").foregroundStyle(.orange)
                                }
                            }
                            .toggleStyle(.checkbox)
                            .disabled(true)
                        }
                        HStack {
                            Text("Source port")
                            TextField("4450", text: $model.oscSourcePort)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 100)
                        }
                        Button("Refresh Interfaces", action: model.refreshLocalNetworkAddresses)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Divider()

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("OSC destinations").font(.headline)
                            Spacer()
                            Button(action: model.addOSCDestination) {
                                Label("Add", systemImage: "plus")
                            }
                        }
                        Text("Each destination has its own IP address and port.")
                            .font(.caption).foregroundStyle(.secondary)
                        ForEach($model.oscDestinations) { $destination in
                            HStack {
                                TextField("Destination IP", text: $destination.address)
                                    .textFieldStyle(.roundedBorder)
                                TextField("4460", text: $destination.port)
                                    .textFieldStyle(.roundedBorder)
                                    .frame(width: 90)
                                Button {
                                    model.removeOSCDestination(id: destination.id)
                                } label: {
                                    Image(systemName: "minus.circle")
                                }
                                .buttonStyle(.plain)
                                .disabled(model.oscDestinations.count == 1)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                Divider()
                HStack {
                    if let message = model.networkConfigurationMessage {
                        Text(message)
                            .font(.caption)
                            .foregroundStyle(message.hasPrefix("Network configuration saved") ? Color.green : Color.orange)
                            .lineLimit(2)
                    }
                    Spacer()
                    Button("Save Network Configuration", action: model.saveNetworkConfiguration)
                        .buttonStyle(.borderedProminent)
                        .tint(model.hasUnsavedNetworkConfiguration ? .accentColor : .gray)
                        .disabled(!model.hasUnsavedNetworkConfiguration)
                }
            }
            .padding(8)
        }
    }

    private func sourceSelectionBinding(_ address: String) -> Binding<Bool> {
        Binding(
            get: { model.selectedOSCSourceAddress == address },
            set: { selected in
                if selected { model.selectedOSCSourceAddress = address }
            }
        )
    }

    private var rekordboxIcon: String {
        guard model.rekordboxVersion != nil else { return "questionmark.app" }
        return model.isRekordboxVersionSupported && model.hasRekordboxMemoryAccess
            ? "checkmark.shield.fill" : "exclamationmark.triangle.fill"
    }

    private var rekordboxColor: Color {
        model.isRekordboxVersionSupported && model.hasRekordboxMemoryAccess ? .green : .orange
    }

    private var rekordboxDetail: String {
        guard model.rekordboxVersion != nil else { return "Install Rekordbox to begin." }
        if !model.isRekordboxVersionSupported {
            return "This version has no compatible memory offsets. Use the Memory Offset Assistant to discover and save its offsets."
        }
        if !model.hasRekordboxMemoryAccess { return model.memoryAccessDetail }
        return "Compatible offsets and memory access are available."
    }

    private func statusCard(_ title: String, _ value: String, _ icon: String, _ color: Color) -> some View {
        GroupBox {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.title2).foregroundStyle(color)
                VStack(alignment: .leading) {
                    Text(title).font(.caption).foregroundStyle(.secondary)
                    Text(value).font(.headline).lineLimit(1)
                }
                Spacer()
            }.padding(6)
        }.frame(maxWidth: .infinity)
    }
}

struct SetupAssistantView: View {
    @EnvironmentObject var model: AppModel
    @State private var confirmResigning = false
    @AppStorage("calibration.deck1InitialBPM") private var deck1InitialBPM = ""
    @AppStorage("calibration.deck2InitialBPM") private var deck2InitialBPM = ""
    @AppStorage("calibration.deck1ChangedBPM") private var deck1ChangedBPM = ""
    @AppStorage("calibration.deck2ChangedBPM") private var deck2ChangedBPM = ""
    @AppStorage("calibration.tolerance") private var scannerTolerance = "0.01"
    @AppStorage("rustScanner.initialMasterBPM") private var initialMasterBPM = ""
    @AppStorage("rustScanner.changedMasterBPM") private var changedMasterBPM = ""
    @AppStorage("rustScanner.restartMasterBPM") private var restartMasterBPM = ""
    @State private var extractionConfirmed = false
    @State private var blindInitialBPM = Array(repeating: "", count: 4)
    @State private var blindChangedBPM = Array(repeating: "", count: 4)
    @State private var selectedCalibrationPhase = 1
    @State private var calibrationActivityStartedAt = Date()

    var body: some View {
        CalibrationWizardView()
            .environmentObject(model)
    }

    private var legacyBody: some View {
        VStack(spacing: 0) {
            calibrationActivityBanner
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Memory Offset Assistant").font(.title2.bold())
                    Text("Prepare Rekordbox memory access before scanning for offsets.")
                        .foregroundStyle(.secondary)
                }

                assistantStep(
                    number: 1,
                    title: "Detect Rekordbox",
                    detail: model.rekordboxVersion.map { "Rekordbox \($0) detected at \(model.rekordboxPath ?? "")" }
                        ?? "Rekordbox was not found in /Applications.",
                    complete: model.rekordboxVersion != nil
                ) {
                    Button("Refresh", action: model.refreshRekordboxStatus)
                }

                assistantStep(
                    number: 2,
                    title: "Enable memory access",
                    detail: signatureDetail,
                    complete: model.hasRekordboxMemoryAccess
                ) {
                    if !model.hasRekordboxMemoryAccess {
                        Button(model.isSigningRekordbox ? "Signing…" : "Re-sign Rekordbox") {
                            confirmResigning = true
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(model.rekordboxPath == nil || model.isRekordboxRunning || model.isSigningRekordbox)
                    }
                }

                assistantStep(
                    number: 3,
                    title: "Check version support",
                    detail: versionDetail,
                    complete: model.isRekordboxVersionSupported
                ) {
                    if !model.isRekordboxVersionSupported && model.hasRekordboxMemoryAccess {
                        Text("Use the scanner below to calibrate this version.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                assistantStep(
                    number: 4,
                    title: "Rust memory pointer calibration",
                    detail: rustScannerDetail,
                    complete: !model.rustStablePointerPath.isEmpty
                ) {
                    if model.hasRekordboxMemoryAccess {
                        if !model.isRekordboxRunning {
                            Button("Launch Rekordbox", action: model.launchRekordbox)
                                .buttonStyle(.borderedProminent)
                            Button("Refresh", action: model.refreshRekordboxStatus)
                        } else {
                            rustMemoryCalibrationGuide
                        }
                    }
                }

                if !model.scannerResults.isEmpty {
                    GroupBox("Historical direct Float matches — not the selected pointer path (\(model.scannerResults.count))") {
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 4) {
                                ForEach(Array(model.scannerResults.enumerated()), id: \.offset) { _, result in
                                    Text(result.replacingOccurrences(of: "RKBX_MATCH\t", with: ""))
                                        .font(.system(.caption, design: .monospaced))
                                        .textSelection(.enabled)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(maxHeight: 180)
                        .padding(5)
                    }
                }

                if !model.rustStablePointerPath.isEmpty {
                    GroupBox("OSC extraction review") {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("The documented master-tempo pointer workflow is complete. Do not create an offsets-macos entry until every additional field below has its own documented discovery evidence and live validation.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            oscReviewRow("Master tempo", model.rustLivePointerValue.isEmpty ? restartMasterBPM : model.rustLivePointerValue, model.rustStablePointerPath, true)
                            oscReviewRow("Pointer rescans", "\(model.rustPointerRescanCount)", model.rustPointerListPath, true)
                            Divider()
                            oscReviewRow("/0/bpm/current", "Deck 1 BPM address required", "Not calibrated", false)
                            oscReviewRow("/1/bpm/current", "Deck 2 BPM address required", "Not calibrated", false)
                            oscReviewRow("/master/bpm/current", "Master deck index required", "Not calibrated", false)
                            oscReviewRow("/*/bpm/original", "Track analysis required", "Not calibrated", false)
                            oscReviewRow("/*/beat/*", "Sample position + beatgrid required", "Not calibrated", false)
                            oscReviewRow("/*/time", "Sample position required", "Not calibrated", false)
                            oscReviewRow("/*/track/*", "Track metadata pointer required", "Not calibrated", false)
                            oscReviewRow("/*/phrase/*", "ANLZ path + beatgrid required", "Not calibrated", false)
                            HStack {
                                Button(extractionConfirmed ? "Master Tempo Confirmed" : "Confirm Master Tempo Path") {
                                    extractionConfirmed = true
                                }
                                .buttonStyle(.borderedProminent)
                                if extractionConfirmed {
                                    Label("Master-tempo path approved; offsets entry remains blocked", systemImage: "checkmark.seal.fill")
                                        .foregroundStyle(.green)
                                }
                            }
                            .padding(.top, 4)
                        }
                        .padding(5)
                    }
                }

                if let message = model.signingMessage {
                    Text(message)
                        .font(.callout)
                        .foregroundStyle(model.hasRekordboxMemoryAccess ? .green : .secondary)
                        .textSelection(.enabled)
                }

                GroupBox("Important") {
                    Text("Re-signing removes the original notarized signature. Rekordbox updates may restore the original signature, in which case this step must be repeated. The scanner is read-only and never writes to Rekordbox memory.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(5)
                }
                }
                .padding(28)
                .padding(.bottom, 120)
            }
            .scrollIndicators(.visible)
        }
        .overlay { calibrationBlockingOverlay }
        .onAppear { selectedCalibrationPhase = recommendedCalibrationPhase }
        .onChange(of: calibrationIsActive) { active in
            if active { calibrationActivityStartedAt = Date() }
        }
        .onChange(of: recommendedCalibrationPhase) { newPhase in
            if selectedCalibrationPhase < newPhase { selectedCalibrationPhase = newPhase }
        }
        .alert("Re-sign Rekordbox?", isPresented: $confirmResigning) {
            Button("Cancel", role: .cancel) {}
            Button("Re-sign", role: .destructive, action: model.resignRekordbox)
        } message: {
            Text("Rekordbox must be closed. Its existing Apple notarization will be removed. The original script will open in Terminal.")
        }
    }

    private var signatureDetail: String {
        if model.hasRekordboxMemoryAccess { return "get-task-allow is present and memory access is ready." }
        if model.isRekordboxRunning { return "Quit Rekordbox before re-signing it." }
        return "Administrator authorization is required to add get-task-allow. Strict signature verification is advisory; live memory access is the deciding test."
    }

    private var versionDetail: String {
        guard let version = model.rekordboxVersion else { return "Complete Rekordbox detection first." }
        return model.isRekordboxVersionSupported
            ? "Compatible offsets are available for Rekordbox \(version)."
            : "No offsets are available for Rekordbox \(version); guided calibration will be required."
    }

    private var rustScannerDetail: String {
        if !model.hasRekordboxMemoryAccess { return model.memoryAccessDetail }
        if !model.isRekordboxRunning { return "Relaunch Rekordbox, load a track, then refresh this assistant." }
        if !model.rustStablePointerPath.isEmpty { return "The live pointer monitor followed two distinct Rekordbox BPM values confirmed by the user." }
        if !model.rustPointerListPath.isEmpty { return "The complete pointer list is on disk. Restart Rekordbox and rescan it with the current Float value." }
        if model.deck1BPMFiltered && model.deck1CandidateCount > 0 { return "The master-tempo candidates are retained. Start the complete Rust pointer scan for all of them." }
        if model.deck1InitialCaptured { return "Change the master tempo and narrow the retained Float addresses again." }
        return "Enter the current master tempo. The Rust scanner will search Rekordbox memory for Float values."
    }

    private var recommendedCalibrationPhase: Int {
        if !model.deck1InitialCaptured { return 1 }
        if !model.deck1BPMFiltered || model.deck1CandidateCount == 0 { return 2 }
        if !deckStructuresComplete { return 3 }
        if model.rustPointerListPath.isEmpty { return 4 }
        if model.rustPointerRescanCount < 2 { return 5 }
        if model.rustStablePointerPath.isEmpty { return 6 }
        return 7
    }

    private var deckStructuresComplete: Bool {
        (0..<4).allSatisfy {
            !model.blindDeckBPMCandidates[$0].isEmpty
                && model.blindDeckPositionMoving[$0]
                && model.blindDeckPositionPaused[$0]
        }
    }

    private var canonicalCalibrationStage: Int {
        if model.rekordboxVersion == nil { return 1 }
        if !model.deck1BPMFiltered || !deckStructuresComplete { return 2 }
        if model.rustPointerRescanCount < 2 || model.rustStablePointerPath.isEmpty { return 3 }
        if model.templateFields.isEmpty { return 4 }
        if !model.templateReadyForGeneration { return 5 }
        return 6
    }

    private func canonicalStageTitle(_ stage: Int) -> String {
        switch stage {
        case 1: return "Detect the installed Rekordbox version"
        case 2: return "Discover Master and deck BPM structures"
        case 3: return "Restart Rekordbox and confirm pointer paths"
        case 4: return "Apply and test the nearest known offsets"
        case 5: return "Confirm every OSC value"
        case 6: return "Generate the offsets-macos entry"
        default: return "Stop without writing offsets"
        }
    }

    private var calibrationIsActive: Bool {
        model.isScanningMemory || model.isMonitoringPointer || model.isInspectingKnownLayout || model.isValidatingTemplate || model.isSigningRekordbox
    }

    private var calibrationIsBlocking: Bool {
        model.isScanningMemory || model.isInspectingKnownLayout || model.isValidatingTemplate || model.isSigningRekordbox
    }

    @ViewBuilder private var calibrationBlockingOverlay: some View {
        if calibrationIsBlocking {
            ZStack {
                Color.black.opacity(0.20).ignoresSafeArea()
                VStack(spacing: 16) {
                    ProgressView().controlSize(.large)
                    Text("Operation in progress").font(.title3.bold())
                    Text(calibrationActivityText)
                        .font(.callout)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 460)
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        Text("Elapsed: \(max(0, Int(context.date.timeIntervalSince(calibrationActivityStartedAt)))) seconds")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Text("Please wait. The application is still working.")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 34).padding(.vertical, 28)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                .overlay {
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(Color.accentColor, lineWidth: 2)
                }
                .shadow(radius: 18)
            }
        }
    }

    private var calibrationActivityText: String {
        if model.isSigningRekordbox { return "Re-signing is running in Terminal…" }
        if model.isValidatingTemplate { return "Testing the nearest offset template against live Rekordbox memory…" }
        if model.isInspectingKnownLayout { return "Inspecting the known deck structure…" }
        if model.isMonitoringPointer { return "Live BPM monitoring is active…" }
        if model.isScanningMemory { return model.scannerMessage.isEmpty ? "Memory operation in progress…" : model.scannerMessage }
        if !model.scannerMessage.isEmpty { return model.scannerMessage }
        return "Ready for calibration Stage \(canonicalCalibrationStage): \(canonicalStageTitle(canonicalCalibrationStage))."
    }

    private var calibrationActivityDetail: String? {
        if model.isScanningMemory && !model.pointerScanProgress.isEmpty {
            return model.pointerScanProgress
        }
        if calibrationIsActive {
            return "Keep Rekordbox open and do not start another calibration action until this operation completes."
        }
        return nil
    }

    private var calibrationHasMessage: Bool {
        !model.scannerMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var calibrationActivityBanner: some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(calibrationIsActive ? Color.accentColor.opacity(0.16) : Color.secondary.opacity(0.10))
                    .frame(width: 44, height: 44)
                if calibrationIsActive {
                    ProgressView().controlSize(.regular)
                } else {
                    Image(systemName: calibrationHasMessage ? "message.fill" : "checkmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(calibrationHasMessage ? .blue : .green)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(calibrationIsActive ? "WORKING — PLEASE WAIT" : (calibrationHasMessage ? "CALIBRATION MESSAGE" : "READY"))
                        .font(.callout.bold())
                        .foregroundStyle(calibrationIsActive ? Color.accentColor : .primary)
                    if calibrationIsActive {
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            Text("\(max(0, Int(context.date.timeIntervalSince(calibrationActivityStartedAt)))) s")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                Text(calibrationActivityText)
                    .font(.callout.weight(.medium))
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                if let detail = calibrationActivityDetail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 16)
            VStack(alignment: .trailing, spacing: 3) {
                Text("Stage \(canonicalCalibrationStage) of 6")
                    .font(.caption.bold())
                Text(canonicalStageTitle(canonicalCalibrationStage))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing)
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
        .background(calibrationIsActive ? Color.accentColor.opacity(0.08) : Color(nsColor: .windowBackgroundColor))
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(calibrationIsActive ? Color.accentColor : Color.secondary.opacity(0.35))
                .frame(height: calibrationIsActive ? 3 : 1)
        }
        .shadow(color: .black.opacity(0.10), radius: 6, y: 2)
    }

    private var calibrationWizardHeader: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Overall workflow — Stage \(canonicalCalibrationStage) of 6")
                            .font(.caption).foregroundStyle(.secondary)
                        Text(canonicalStageTitle(canonicalCalibrationStage)).font(.title3.bold())
                        Text("Current action — \(calibrationPhaseTitle(selectedCalibrationPhase))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Back") { selectedCalibrationPhase = previousCalibrationPhase }
                        .disabled(selectedCalibrationPhase == 1)
                    Button("Current Step") { selectedCalibrationPhase = recommendedCalibrationPhase }
                        .disabled(selectedCalibrationPhase == recommendedCalibrationPhase)
                    Button("Continue") { selectedCalibrationPhase = nextCalibrationPhase }
                        .buttonStyle(.borderedProminent)
                        .disabled(selectedCalibrationPhase >= recommendedCalibrationPhase || calibrationIsActive)
                }
                HStack(spacing: 6) {
                    ForEach(1...6, id: \.self) { stage in
                        VStack(spacing: 4) {
                            Capsule()
                                .fill(stage < canonicalCalibrationStage ? Color.green : (stage == canonicalCalibrationStage ? Color.accentColor : Color.secondary.opacity(0.25)))
                                .frame(height: 5)
                            Text("\(stage)").font(.caption2)
                                .foregroundStyle(stage == canonicalCalibrationStage ? .primary : .secondary)
                        }
                    }
                }
                if selectedCalibrationPhase < recommendedCalibrationPhase {
                    Label("Review mode — existing results are preserved. Use Current Step to return to the active phase.", systemImage: "arrow.uturn.backward.circle")
                        .font(.caption).foregroundStyle(.blue)
                }
            }.padding(5)
        }
    }

    private var previousCalibrationPhase: Int {
        return max(1, selectedCalibrationPhase - 1)
    }

    private var nextCalibrationPhase: Int {
        return min(selectedCalibrationPhase + 1, recommendedCalibrationPhase)
    }

    private func calibrationPhaseTitle(_ phase: Int) -> String {
        switch phase {
        case 1: return "Capture the live Master BPM"
        case 2: return "Narrow the retained Float addresses"
        case 3: return "Confirm each deck BPM and playback position"
        case 4: return "Create the complete pointer list"
        case 5: return "Restart Rekordbox and rescan twice"
        case 6: return "Validate the stable pointer live"
        case 7: return "Test the nearest known offset structure"
        default: return "Calibration"
        }
    }

    private var rustMemoryCalibrationGuide: some View {
        VStack(alignment: .leading, spacing: 16) {
            calibrationWizardHeader

            if selectedCalibrationPhase == 1 {
                GroupBox("Stage 2 · Task 1 — Find the live Master BPM") {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Enter the BPM currently displayed by the master deck. The Rust engine scans readable Rekordbox memory for aligned Float values; it never writes to Rekordbox.")
                        .font(.caption).foregroundStyle(.secondary)
                    HStack {
                        statusIcon(model.deck1InitialCaptured)
                        Text("Master BPM").frame(width: 125, alignment: .leading)
                        TextField("e.g. 128.00", text: $initialMasterBPM).frame(width: 115)
                        Button(model.deck1InitialCaptured ? "Scan Again" : "Scan Float Memory") {
                            model.scanMemory(for: initialMasterBPM, toleranceText: scannerTolerance, deck: 1, verification: false)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(initialMasterBPM.isEmpty || model.isScanningMemory)
                        if model.deck1InitialCaptured {
                            Text("\(model.deck1InitialCandidateCount) candidates")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }.padding(5)
                }
            }

            if selectedCalibrationPhase == 2 && model.deck1InitialCaptured {
                GroupBox("Stage 2 · Task 2 — Narrow the same Master address") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Change the master deck pitch or change which deck is master without restarting Rekordbox. Enter the new displayed tempo. Rust reads only the retained addresses and removes values that no longer match. Repeat with clearly different values; synchronized copies may legitimately leave several candidates.")
                            .font(.caption).foregroundStyle(.secondary)
                        HStack {
                            statusIcon(model.deck1Verified)
                            Text("Changed BPM").frame(width: 125, alignment: .leading)
                            TextField("New master BPM", text: $changedMasterBPM).frame(width: 115)
                            Button(model.deck1Verified ? "Verify Again" : "Filter Retained Addresses") {
                                model.scanMemory(for: changedMasterBPM, toleranceText: scannerTolerance, deck: 1, verification: true)
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(changedMasterBPM.isEmpty || model.isScanningMemory)
                            Text("\(model.deck1CandidateCount) retained")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Text("The address is accepted only after it follows repeated master-tempo changes at the same location.")
                            .font(.caption2).foregroundStyle(.orange)
                        if model.deck1BPMFiltered && model.deck1CandidateCount > 1 {
                            Label("If the same candidates survive another distinct tempo, continue to the deck-structure task. The later pointer scan will preserve every candidate.", systemImage: "arrow.down.circle")
                                .font(.caption2).foregroundStyle(.blue)
                        }
                    }.padding(5)
                }
            }

            if selectedCalibrationPhase == 4 && model.deck1BPMFiltered && model.deck1CandidateCount > 0 {
                GroupBox("Stage 3 preparation · Task 4 — Save the complete pointer scan") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Rust performs a reverse pointer scan for all \(model.deck1CandidateCount) retained candidate(s) and streams every resulting module-relative path to one file. No candidate is selected arbitrarily and no UI or in-memory result cap is applied.")
                            .font(.caption).foregroundStyle(.secondary)
                        Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 5) {
                            GridRow { Text("Maximum offset value"); Text("4095").monospaced() }
                            GridRow { Text("Maximum level"); Text("4").monospaced() }
                            GridRow { Text("Maximum different offsets per node"); Text("16").monospaced() }
                        }.font(.caption)
                        HStack {
                            statusIcon(!model.rustPointerListPath.isEmpty)
                            Button(model.isScanningMemory ? "Scanning…" : "Create Complete Pointer List", action: model.scanCompleteMasterPointerList)
                                .buttonStyle(.borderedProminent)
                                .disabled(model.isScanningMemory)
                            Text(model.rustPointerListPath.isEmpty ? "No pointer list created" : model.rustPointerListPath)
                                .font(.system(.caption2, design: .monospaced))
                                .lineLimit(2)
                                .textSelection(.enabled)
                        }
                        if !model.pointerScanProgress.isEmpty && model.isScanningMemory {
                            Text(model.pointerScanProgress.components(separatedBy: .newlines).suffix(3).joined(separator: "\n"))
                                .font(.system(.caption2, design: .monospaced))
                        }
                        Label("The .ptr file is complete only after the engine writes its COMPLETE record and atomically replaces the .partial file.", systemImage: "externaldrive.badge.checkmark")
                            .font(.caption2).foregroundStyle(.secondary)
                    }.padding(5)
                }
            }

            if selectedCalibrationPhase == 5 && !model.rustPointerListPath.isEmpty {
                GroupBox("Stage 3 · Task 5 — Restart and rescan by Float value") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Restart Rekordbox, load tracks, set a master deck, and enter its current tempo. Rust resolves every saved path from the new module base and writes every path whose final Float matches. Repeat after further restarts.")
                            .font(.caption).foregroundStyle(.secondary)
                        HStack {
                            statusIcon(model.rustPointerRescanCount > 0)
                            Text("Current master BPM").frame(width: 145, alignment: .leading)
                            TextField("Current BPM", text: $restartMasterBPM).frame(width: 115)
                            Button("Rescan Complete List") {
                                model.rescanMasterPointerList(valueText: restartMasterBPM, toleranceText: scannerTolerance)
                            }
                                .buttonStyle(.borderedProminent)
                                .disabled(restartMasterBPM.isEmpty || model.isScanningMemory)
                            Text("Rescan \(model.rustPointerRescanCount): \(model.rustPointerPathCount) survived / \(model.rustPointerTestedCount) tested")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }.padding(5)
                }
            }

            if selectedCalibrationPhase == 6 && model.rustPointerRescanCount > 0 {
                GroupBox("Stage 3 · Task 6 — Validate the stable path live") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Rust proposes the shortest surviving path, then the smallest total offsets. Start live monitoring, move the Rekordbox pitch control, and compare the continuously refreshed memory value with Rekordbox. Confirm two clearly different matching values.")
                            .font(.caption).foregroundStyle(.secondary)
                        HStack(alignment: .top) {
                            statusIcon(!model.rustStablePointerPath.isEmpty)
                            Text("Candidate path").frame(width: 100, alignment: .leading)
                            Text(model.rustStablePointerPath.isEmpty ? model.rustBestPointerPath : model.rustStablePointerPath)
                                .font(.system(.caption, design: .monospaced))
                                .textSelection(.enabled)
                            Spacer()
                            Text(model.rustStablePointerPath.isEmpty ? "Not yet validated" : "Live validated")
                                .font(.caption).foregroundStyle(model.rustStablePointerPath.isEmpty ? .orange : .green)
                        }
                        HStack(spacing: 12) {
                            Button(model.isMonitoringPointer ? "Stop Live Monitor" : "Start Live Monitor") {
                                if model.isMonitoringPointer { model.stopPointerMonitor() }
                                else { model.startPointerMonitor() }
                            }
                            .buttonStyle(.borderedProminent)
                            Text("Memory BPM")
                            Text(model.rustLivePointerValue.isEmpty ? "—" : model.rustLivePointerValue)
                                .font(.system(.title2, design: .monospaced).bold())
                                .foregroundStyle(model.isMonitoringPointer ? .green : .primary)
                                .frame(minWidth: 110, alignment: .leading)
                            Text(model.rustLivePointerAddress)
                                .font(.system(.caption2, design: .monospaced))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button("This Value Matches Rekordbox") {
                                model.confirmLivePointerValueMatchesRekordbox()
                            }
                            .disabled(model.rustLivePointerValue.isEmpty || !model.isMonitoringPointer)
                            Text("\(model.rustConfirmedLiveValueCount)/2 distinct values")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        if !model.configuredMasterBPMValue.isEmpty {
                            HStack(spacing: 12) {
                                Image(systemName: model.discoveredPathMatchesConfiguration ? "checkmark.seal.fill" : "xmark.octagon.fill")
                                    .foregroundStyle(model.discoveredPathMatchesConfiguration ? .green : .red)
                                Text("\(model.rekordboxVersion ?? "Unknown") configured reference")
                                    .frame(width: 180, alignment: .leading)
                                Text("Master Deck \(model.configuredMasterDeck)")
                                Text("BPM \(model.configuredMasterBPMValue)")
                                    .font(.system(.body, design: .monospaced).bold())
                                Text(model.configuredMasterBPMAddress)
                                    .font(.system(.caption2, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text(model.discoveredPathMatchesConfiguration ? "Method agrees (±0.01)" : "Method disagrees")
                                    .font(.caption)
                                    .foregroundStyle(model.discoveredPathMatchesConfiguration ? .green : .red)
                            }
                            Text("Diagnostic only: this reference is computed from the configured master-deck index plus that deck’s known BPM path. Agreement indicates that the discovery method is observing the correct master BPM; it does not validate or approve the discovered pointer path.")
                                .font(.caption2).foregroundStyle(.secondary)
                            Text(model.diagnosticAgreementValueCount >= 2
                                 ? "Method check supported at \(model.diagnosticAgreementValueCount) distinct BPM values. Calibration state remains unchanged."
                                 : "Move the Master deck pitch: agreement must be observed at more than one distinct BPM before the method can be considered supported.")
                                .font(.caption)
                                .foregroundStyle(model.diagnosticAgreementValueCount >= 2 ? .green : .blue)
                        } else if model.isMonitoringPointer && model.rekordboxVersion == "7.2.18" {
                            Label("The configured 7.2.18 diagnostic reference could not be read.", systemImage: "exclamationmark.triangle.fill")
                                .font(.caption).foregroundStyle(.orange)
                        }
                        if model.rustConfirmedLiveValueCount == 1 {
                            Label("Now move the Rekordbox pitch to a clearly different BPM. Do not type that BPM in RKBX Link UI; wait for the live memory display to change, compare it, then confirm again.", systemImage: "slider.horizontal.3")
                                .font(.caption).foregroundStyle(.blue)
                        }
                    }.padding(5)
                }
            }

            if selectedCalibrationPhase == 7 && model.isRekordboxVersionSupported {
                GroupBox("Stage 4 — Study the known deck structure") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Reference-version experiment only. Rust resolves the configured BPM, sample-position, TrackInfo and ANLZ paths for every deck and records their live addresses and contents. This does not infer offsets for a newer Rekordbox version.")
                            .font(.caption).foregroundStyle(.secondary)
                        HStack {
                            Button(model.isInspectingKnownLayout ? "Inspecting…" : "Capture Known Layout", action: model.inspectKnownLayout)
                                .buttonStyle(.borderedProminent)
                                .disabled(model.isInspectingKnownLayout || model.isScanningMemory)
                            Text("Load different tracks on the decks, capture, then repeat after changing them.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        if !model.knownLayoutResults.isEmpty {
                            HStack(spacing: 18) {
                                Label("\(model.knownANLZBeatgridCount)/\(model.knownLayoutResults.count) DAT beatgrids verified",
                                      systemImage: model.knownANLZBeatgridCount == model.knownLayoutResults.count ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                    .foregroundStyle(model.knownANLZBeatgridCount == model.knownLayoutResults.count ? .green : .orange)
                                Label("\(model.knownANLZPhraseCount)/\(model.knownLayoutResults.count) EXT phrase structures found",
                                      systemImage: model.knownANLZPhraseCount == model.knownLayoutResults.count ? "checkmark.circle.fill" : "info.circle.fill")
                                    .foregroundStyle(model.knownANLZPhraseCount == model.knownLayoutResults.count ? .green : .secondary)
                            }
                            .font(.caption)
                            ScrollView(.horizontal) {
                                VStack(alignment: .leading, spacing: 6) {
                                    ForEach(Array(model.knownLayoutResults.enumerated()), id: \.offset) { _, row in
                                        Text(row.replacingOccurrences(of: "RKBX_LAYOUT\t", with: ""))
                                            .font(.system(.caption2, design: .monospaced))
                                            .textSelection(.enabled)
                                    }
                                }
                            }
                            .frame(maxHeight: 180)
                        }
                        Text("A DAT result is verified automatically only when the path exists, the file parses, and it contains a non-empty beatgrid. EXT phrase data is reported separately because some tracks may not contain phrase analysis.")
                            .font(.caption2).foregroundStyle(.secondary)
                        Label("Observation stage: no discovered path is written to offsets-macos.", systemImage: "eye.fill")
                            .font(.caption2).foregroundStyle(.blue)
                    }.padding(5)
                }
            }

            if selectedCalibrationPhase == 7 && !model.isRekordboxVersionSupported {
                GroupBox("Stage 4 — Test offsets from the nearest known version") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Discovery and restart confirmation are complete. Test the internal offsets from the closest supported Rekordbox version against the newly identified roots. A plausible result remains a candidate until you confirm every live value in Stage 5.")
                            .font(.caption).foregroundStyle(.secondary)
                        HStack {
                            Button(model.isValidatingTemplate ? "Testing…" : "Test Nearest Version Offsets", action: model.validateNearestOffsetTemplate)
                                .buttonStyle(.borderedProminent)
                                .disabled(model.isValidatingTemplate || model.isScanningMemory)
                            if !model.templateSourceVersion.isEmpty {
                                Text("Source: \(model.templateSourceVersion)").font(.caption.bold())
                            }
                            Spacer()
                            if !model.templateFields.isEmpty {
                                Text("\(model.templateFields.filter(\.candidate).count)/\(model.templateFields.count) plausible")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        ForEach(model.templateFields) { item in
                            HStack {
                                Label(item.candidate ? "Candidate" : "Rejected",
                                      systemImage: item.candidate ? "questionmark.circle.fill" : "xmark.circle.fill")
                                    .foregroundStyle(item.candidate ? .orange : .red)
                                    .frame(width: 105, alignment: .leading)
                                Text(item.field).frame(width: 100, alignment: .leading)
                                Text(item.deck == 0 ? "Master" : "Deck \(item.deck)").frame(width: 65, alignment: .leading)
                                Text(item.path).font(.system(.caption2, design: .monospaced)).lineLimit(1)
                                Spacer()
                                Text(item.value.isEmpty ? "—" : item.value).monospaced()
                            }.font(.caption)
                        }
                        Label("Nothing is written to offsets-macos before the explicit Stage 5 confirmations.", systemImage: "shield.lefthalf.filled")
                            .font(.caption2).foregroundStyle(.blue)
                    }.padding(5)
                }
            }

            if selectedCalibrationPhase == 7 && !model.templateFields.isEmpty {
                GroupBox("Stage 5 — Confirm every value required by OSC") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Refresh after changing BPM, playback, Master deck and loaded tracks. Confirm a row only when the displayed live value follows the corresponding Rekordbox control or content. A rejected or unconfirmed row stops generation.")
                            .font(.caption).foregroundStyle(.secondary)
                        HStack {
                            Button("Refresh Current Rekordbox Values", action: model.refreshDiscoveredLiveValues)
                                .buttonStyle(.borderedProminent)
                                .disabled(model.isValidatingTemplate || model.isScanningMemory)
                            Text("\(model.confirmedTemplateFieldIDs.count) of 17 confirmed")
                                .font(.caption.bold())
                            Spacer()
                            if !model.templateFields.allSatisfy(\.candidate) {
                                Label("At least one required path was rejected", systemImage: "xmark.octagon.fill")
                                    .foregroundStyle(.red)
                            }
                        }
                        Divider()
                        ForEach(model.templateFields) { item in
                            HStack(spacing: 10) {
                                Image(systemName: item.candidate ? "questionmark.circle.fill" : "xmark.circle.fill")
                                    .foregroundStyle(item.candidate ? .orange : .red)
                                    .frame(width: 18)
                                Text(item.deck == 0 ? "Master" : "Deck \(item.deck)")
                                    .frame(width: 62, alignment: .leading)
                                Text(item.field.replacingOccurrences(of: "_", with: " "))
                                    .frame(width: 105, alignment: .leading)
                                Text(item.value.isEmpty ? "No readable value" : item.value)
                                    .font(.system(.caption, design: .monospaced))
                                    .lineLimit(2)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .textSelection(.enabled)
                                Text(item.path)
                                    .font(.system(.caption2, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .frame(width: 190, alignment: .leading)
                                Toggle("Confirmed", isOn: Binding(
                                    get: { model.confirmedTemplateFieldIDs.contains(item.id) },
                                    set: { model.setTemplateFieldConfirmed(item, confirmed: $0) }
                                ))
                                .toggleStyle(.checkbox)
                                .disabled(!item.candidate)
                                .frame(width: 105, alignment: .leading)
                            }
                        }
                        if !model.templateReadyForGeneration {
                            Label("Generation remains blocked until all 17 rows are plausible and confirmed.", systemImage: "lock.fill")
                                .font(.caption).foregroundStyle(.orange)
                        }
                    }.padding(5)
                }

                GroupBox("Stage 6 — Generate offsets-macos") {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Button("Generate Offsets Entry", action: model.generateOffsetsEntry)
                                .buttonStyle(.borderedProminent)
                                .disabled(!model.templateReadyForGeneration)
                            Button("Export Complete offsets-macos File", action: model.exportGeneratedOffsetsFile)
                                .disabled(model.generatedOffsetsEntry.isEmpty)
                            Spacer()
                            Label(model.generatedOffsetsEntry.isEmpty ? "Not generated" : "Ready to export",
                                  systemImage: model.generatedOffsetsEntry.isEmpty ? "doc.badge.ellipsis" : "checkmark.seal.fill")
                                .foregroundStyle(model.generatedOffsetsEntry.isEmpty ? Color.secondary : Color.green)
                        }
                        if !model.generatedOffsetsEntry.isEmpty {
                            Text("Review the exact entry before export. Export creates a complete new offsets-macos file and never modifies the existing source file.")
                                .font(.caption).foregroundStyle(.secondary)
                            ScrollView(.horizontal) {
                                Text(model.generatedOffsetsEntry)
                                    .font(.system(.caption, design: .monospaced))
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .frame(minHeight: 220, maxHeight: 360)
                        }
                    }.padding(5)
                }
            }

            if selectedCalibrationPhase == 3 && model.deck1BPMFiltered {
                GroupBox("Calibration Stage 2 — Identify deck BPM and position structures") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(model.knownLayoutResults.isEmpty
                             ? "Give every deck a different BPM. Capture and filter its BPM addresses first. Then play only that deck and observe its position; finally pause it and observe again. A deck structure is accepted only when the associated position moves during playback and remains stable while paused."
                             : "Configured BPM offsets do not participate in discovery. Capture and filter each deck’s BPM, then confirm that its associated position moves while that deck plays and remains stable after it is paused. The known reference is displayed only for diagnostic comparison.")
                            .font(.caption).foregroundStyle(.secondary)
                        ForEach(0..<4, id: \.self) { deck in
                            VStack(alignment: .leading, spacing: 7) {
                                HStack(spacing: 10) {
                                    statusIcon(model.blindDeckPositionMoving[deck] && model.blindDeckPositionPaused[deck])
                                    Text("Deck \(deck + 1)").frame(width: 60, alignment: .leading)
                                    TextField("Initial BPM", text: $blindInitialBPM[deck]).frame(width: 100)
                                    Button(model.blindDeckBPMCaptured[deck] ? "Capture Again" : "Capture") {
                                        model.scanBlindDeckBPM(deck: deck, valueText: blindInitialBPM[deck], toleranceText: scannerTolerance, initial: true)
                                    }
                                    .disabled(blindInitialBPM[deck].isEmpty || model.isScanningMemory)
                                    TextField("Changed BPM", text: $blindChangedBPM[deck]).frame(width: 105)
                                    Button("Filter") {
                                        model.scanBlindDeckBPM(deck: deck, valueText: blindChangedBPM[deck], toleranceText: scannerTolerance, initial: false)
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .disabled(blindChangedBPM[deck].isEmpty || model.blindDeckBPMCandidates[deck].isEmpty || model.isScanningMemory)
                                    Text("\(model.blindDeckBPMCandidates[deck].count) retained")
                                        .font(.caption).foregroundStyle(.secondary).frame(width: 75, alignment: .leading)
                                    if let reference = model.configuredBPMAddress(for: deck) {
                                        let included = model.blindDeckBPMCandidates[deck].contains(reference)
                                        Label(included ? "Reference included" : "Reference not retained",
                                              systemImage: included ? "checkmark.seal.fill" : "questionmark.diamond.fill")
                                            .font(.caption)
                                            .foregroundStyle(included ? .green : .orange)
                                    }
                                }
                                HStack(spacing: 10) {
                                    Text("Position").font(.caption.bold()).frame(width: 92, alignment: .trailing)
                                    Button("Observe While Playing") {
                                        model.observeBlindDeckPosition(deck: deck, shouldMove: true)
                                    }
                                    .disabled(model.blindDeckBPMCandidates[deck].isEmpty || model.isScanningMemory)
                                    Label(model.blindDeckPositionMoving[deck] ? "Movement confirmed" : "Not observed",
                                          systemImage: model.blindDeckPositionMoving[deck] ? "play.circle.fill" : "play.circle")
                                        .font(.caption)
                                        .foregroundStyle(model.blindDeckPositionMoving[deck] ? .green : .secondary)
                                    Button("Observe While Paused") {
                                        model.observeBlindDeckPosition(deck: deck, shouldMove: false)
                                    }
                                    .disabled(!model.blindDeckPositionMoving[deck] || model.isScanningMemory)
                                    Label(model.blindDeckPositionPaused[deck] ? "Pause confirmed" : "Not observed",
                                          systemImage: model.blindDeckPositionPaused[deck] ? "pause.circle.fill" : "pause.circle")
                                        .font(.caption)
                                        .foregroundStyle(model.blindDeckPositionPaused[deck] ? .green : .secondary)
                                }
                                if deck < 3 { Divider() }
                            }
                        }
                        Label("Diagnostic separation: the configured addresses never participate in capture or filtering.", systemImage: "eye.fill")
                            .font(.caption2).foregroundStyle(.blue)
                    }.padding(5)
                }

                if deckStructuresComplete {
                    GroupBox("Stage 2 complete — All four deck structures confirmed") {
                        VStack(alignment: .leading, spacing: 10) {
                            Label("Master BPM and all four deck BPM/position structures have passed live behavioral checks.", systemImage: "checkmark.seal.fill")
                                .foregroundStyle(.green)
                            if model.rustPointerRescanCount >= 2 {
                                Label("Stage 3 is also complete: the saved Master pointer path survived \(model.rustPointerRescanCount) Rekordbox restart rescans.", systemImage: "checkmark.seal.fill")
                                    .foregroundStyle(.green)
                            } else {
                                Label("Next: restart Rekordbox and confirm the saved pointer paths.", systemImage: "arrow.right.circle.fill")
                                    .foregroundStyle(.blue)
                            }
                        }.padding(5)
                    }

                    if model.rustPointerRescanCount >= 2 {
                        GroupBox("Stage 4 — Test offsets from the nearest known version") {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Only now, after discovery and restart confirmation, test the internal offsets from the closest supported Rekordbox version against the newly identified roots. These are diagnostic candidates until every live value is confirmed in Stage 5.")
                                    .font(.caption).foregroundStyle(.secondary)
                                HStack {
                                    Button(model.isValidatingTemplate ? "Testing…" : "Test Nearest Version Offsets", action: model.validateNearestOffsetTemplate)
                                        .buttonStyle(.borderedProminent)
                                        .disabled(model.isValidatingTemplate || model.isScanningMemory)
                                    if !model.templateSourceVersion.isEmpty {
                                        Text("Source: \(model.templateSourceVersion)").font(.caption.bold())
                                    }
                                    Spacer()
                                    if !model.templateFields.isEmpty {
                                        Text("\(model.templateFields.filter(\.candidate).count)/\(model.templateFields.count) plausible")
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                if !model.templateFields.isEmpty {
                                    ForEach(model.templateFields) { item in
                                        HStack {
                                            Label(item.candidate ? "Candidate" : "Rejected",
                                                  systemImage: item.candidate ? "questionmark.circle.fill" : "xmark.circle.fill")
                                                .foregroundStyle(item.candidate ? .orange : .red)
                                                .frame(width: 105, alignment: .leading)
                                            Text(item.field).frame(width: 100, alignment: .leading)
                                            Text(item.deck == 0 ? "Master" : "Deck \(item.deck)").frame(width: 65, alignment: .leading)
                                            Text(item.path).font(.system(.caption2, design: .monospaced)).lineLimit(1)
                                            Spacer()
                                            Text(item.value.isEmpty ? "—" : item.value).monospaced()
                                        }.font(.caption)
                                    }
                                }
                                Label("No result is written to offsets-macos before the explicit Stage 5 confirmations.", systemImage: "shield.lefthalf.filled")
                                    .font(.caption2).foregroundStyle(.blue)
                            }.padding(5)
                        }
                    }
                }
            }

            HStack {
                Button("Refresh Rekordbox", action: model.refreshRekordboxStatus)
                if model.isScanningMemory { Button("Cancel Scan", role: .destructive, action: model.cancelPointerScan) }
                Spacer()
                Button("Reset Rust Scanner", role: .destructive) {
                    model.resetCalibration()
                    resetRustScannerInputs()
                }
            }
        }
    }

    private func statusIcon(_ complete: Bool) -> some View {
        Image(systemName: complete ? "checkmark.circle.fill" : "circle")
            .foregroundStyle(complete ? .green : .secondary)
    }

    private func resetRustScannerInputs() {
        initialMasterBPM = ""
        changedMasterBPM = ""
        restartMasterBPM = ""
        extractionConfirmed = false
    }

    private func calibrationRow(
        title: String,
        value: Binding<String>,
        button: String,
        complete: Bool,
        count: Int,
        action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: complete ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(complete ? .green : .secondary)
            Text(title).frame(width: 130, alignment: .leading)
            TextField("e.g. 128.00", text: value).frame(width: 115)
            Button(button, action: action)
                .buttonStyle(.borderedProminent)
                .disabled(model.isScanningMemory || value.wrappedValue.isEmpty)
            if complete { Text("\(count) retained address\(count == 1 ? "" : "es")").font(.caption).foregroundStyle(.secondary) }
        }
    }

    private func oscReviewRow(_ address: String, _ value: String, _ source: String, _ ready: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: ready ? "checkmark.circle.fill" : "clock.badge.exclamationmark")
                .foregroundStyle(ready ? .green : .orange)
            Text(address).font(.system(.caption, design: .monospaced)).frame(width: 170, alignment: .leading)
            Text(value).font(.caption).frame(maxWidth: .infinity, alignment: .leading)
            Text(source).font(.system(.caption2, design: .monospaced)).foregroundStyle(.secondary)
        }
    }

    private func assistantStep<Actions: View>(
        number: Int,
        title: String,
        detail: String,
        complete: Bool,
        @ViewBuilder actions: () -> Actions
    ) -> some View {
        GroupBox {
            HStack(spacing: 15) {
                ZStack {
                    Circle().fill(complete ? Color.green : Color.secondary.opacity(0.18))
                    if complete {
                        Image(systemName: "checkmark").foregroundStyle(.white).fontWeight(.bold)
                    } else {
                        Text("\(number)").fontWeight(.semibold)
                    }
                }.frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.headline)
                    Text(detail).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                }
                Spacer()
                actions()
            }.padding(7)
        }
    }
}

struct CalibrationWizardView: View {
    @EnvironmentObject var model: AppModel
    @AppStorage("calibrationWizard.schemaVersion") private var wizardSchemaVersion = 0
    @AppStorage("calibrationWizard.rekordboxVersion") private var wizardRekordboxVersion = ""
    @AppStorage("calibrationWizard.stage") private var stage = 1
    @AppStorage("calibrationWizard.discoveryPass") private var discoveryPass = 1
    @AppStorage("calibrationWizard.stage1Checked") private var stage1Checked = false
    @State private var confirmResigning = false
    @AppStorage("calibrationWizard.masterInitialBPM") private var masterInitialBPM = ""
    @AppStorage("calibrationWizard.masterChangedBPM") private var masterChangedBPM = ""
    @AppStorage("calibrationWizard.restartMasterBPM") private var restartMasterBPM = ""
    @State private var restartDeckBPM = Array(repeating: "", count: 4)
    @State private var initialDeckBPM = Array(repeating: "", count: 4)
    @State private var changedDeckBPM = Array(repeating: "", count: 4)
    @AppStorage("calibrationWizard.tolerance") private var tolerance = "0.01"
    @AppStorage("calibrationWizard.masterDeckIndex") private var masterDeckIndex = 0
    @State private var activeTreatment: String?
    @State private var operationStartedAt = Date()
    @AppStorage("calibrationWizard.firstTrackTitle") private var firstTrackTitle = ""
    @AppStorage("calibrationWizard.changedTrackTitle") private var changedTrackTitle = ""
    @State private var liveDeckTitles = Array(repeating: "", count: 4)
    @State private var stageSevenAutoRefreshStarted = false
    @AppStorage("calibrationWizard.restartTrackTitle") private var restartTrackTitle = ""

    private var isWorking: Bool {
        model.isScanningMemory || model.isInspectingKnownLayout || model.isValidatingTemplate || model.isSigningRekordbox
    }

    private var initialScanComplete: Bool {
        model.deck1InitialCaptured && model.blindDeckBPMCaptured.allSatisfy { $0 }
    }

    private var secondScanComplete: Bool {
        model.deck1BPMFiltered && model.deck1CandidateCount > 0
            && model.blindDeckBPMCandidates.allSatisfy { !$0.isEmpty }
    }

    private var structuresComplete: Bool {
        (0..<4).allSatisfy {
            !model.blindDeckBPMCandidates[$0].isEmpty
                && model.blindDeckPositionMoving[$0]
                && model.blindDeckPositionPaused[$0]
        }
    }

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                HStack {
                    Text("Rekordbox Offset Calibration").font(.title2.bold())
                    Spacer()
                    Text("Step \(stage) of 8").font(.headline).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 30).padding(.vertical, 18)
                Divider()
                HStack(spacing: 0) {
                    ScrollView {
                        GroupBox {
                            VStack(alignment: .leading, spacing: 18) {
                                stepTimeline
                                Divider()
                                stepHeading
                                Divider()
                                stageContent
                                Divider()
                                navigation
                            }.padding(20)
                        }
                        .padding(20)
                    }
                    .scrollIndicators(.visible)
                    .frame(maxWidth: .infinity)
                    Divider()
                    calibrationResultsPanel
                        .frame(minWidth: 480, idealWidth: 540, maxWidth: 600)
                }
            }
            if isWorking { workingOverlay }
        }
        .alert("Re-sign Rekordbox?", isPresented: $confirmResigning) {
            Button("Cancel", role: .cancel) {}
            Button("Re-sign", role: .destructive, action: model.resignRekordbox)
        } message: {
            Text("Rekordbox must be closed. Its existing Apple notarization will be removed. The original script will open in Terminal.")
        }
        .onChange(of: isWorking) { working in
            if !working {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { activeTreatment = nil }
            }
        }
        .onAppear {
            if wizardSchemaVersion < 2 {
                resetWizardForSchemaTwo()
                wizardSchemaVersion = 2
            }
            synchronizeWizardVersion()
            stage = min(max(stage, 1), 8)
            discoveryPass = min(max(discoveryPass, 1), 3)
            restoreWizardArrays()
        }
        .onChange(of: model.rekordboxVersion) { _ in synchronizeWizardVersion() }
        .onChange(of: initialDeckBPM) { _ in saveWizardArrays() }
        .onChange(of: changedDeckBPM) { _ in saveWizardArrays() }
        .onChange(of: restartDeckBPM) { _ in saveWizardArrays() }
        .onChange(of: liveDeckTitles) { _ in saveWizardArrays() }
    }

    private var stepTimeline: some View {
        HStack(spacing: 0) {
            ForEach(1...8, id: \.self) { stepNumber in
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        stage = stepNumber
                    }
                } label: {
                    VStack(spacing: 6) {
                        ZStack {
                            Circle()
                                .fill(timelineColor(for: stepNumber))
                                .frame(width: 34, height: 34)
                            if stepIsComplete(stepNumber) && stepNumber != stage {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(.white)
                            } else {
                                Text("\(stepNumber)")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(stepNumber > stage && !stepIsComplete(stepNumber) ? Color.primary : Color.white)
                            }
                        }
                        Text("STEP \(stepNumber)")
                            .font(.caption2.weight(stepNumber == stage ? .bold : .medium))
                            .foregroundStyle(stepNumber == stage ? Color.accentColor : Color.secondary)
                    }
                    .frame(minWidth: 58)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isWorking)
                .accessibilityLabel("Step \(stepNumber), \(title(for: stepNumber))")

                if stepNumber < 8 {
                    Capsule()
                        .fill(timelineConnectorColor(after: stepNumber))
                        .frame(maxWidth: .infinity)
                        .frame(height: 5)
                        .padding(.horizontal, 5)
                        .offset(y: -10)
                }
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 2)
    }

    private func timelineColor(for stepNumber: Int) -> Color {
        if stepNumber == stage { return .blue }
        if stepIsComplete(stepNumber) { return .green }
        if stepNumber < stage { return .orange }
        return Color.secondary.opacity(0.22)
    }

    private func timelineConnectorColor(after stepNumber: Int) -> Color {
        if stepNumber < stage && stepIsComplete(stepNumber) { return .green }
        if stepNumber == stage { return .blue.opacity(0.65) }
        if stepNumber < stage { return .orange.opacity(0.7) }
        return Color.secondary.opacity(0.18)
    }

    private func stepIsComplete(_ stepNumber: Int) -> Bool {
        switch stepNumber {
        case 1:
            return stage1Checked && model.rekordboxVersion != nil && model.hasRekordboxMemoryAccess
        case 2:
            return liveStageTwoComplete || durableStageTwoComplete
        case 3:
            return liveStageThreeComplete || durableStageThreeComplete
        case 4:
            return durableStageFourComplete
        case 5:
            return durableStageFiveComplete
        case 6:
            return durableStageSixComplete
        case 7:
            return model.templateReadyForGeneration
        case 8:
            return !model.generatedOffsetsEntry.isEmpty
        default:
            return false
        }
    }

    private func title(for stepNumber: Int) -> String {
        switch stepNumber {
        case 1: return "Identify the installed version"
        case 2: return "Identify the memory structures"
        case 3: return "Confirm paths after restarting Rekordbox"
        case 4: return "Confirm the Master Deck Index"
        case 5: return "Discover and validate TrackInfo"
        case 6: return "Discover and validate ANLZ paths"
        case 7: return "Confirm every value required by OSC"
        default: return "Save Offset"
        }
    }

    private func resetWizardForSchemaTwo() {
        model.resetCalibration()
        stage = 1
        discoveryPass = 1
        stage1Checked = false
        masterInitialBPM = ""
        masterChangedBPM = ""
        restartMasterBPM = ""
        firstTrackTitle = ""
        changedTrackTitle = ""
        restartTrackTitle = ""
        initialDeckBPM = Array(repeating: "", count: 4)
        changedDeckBPM = Array(repeating: "", count: 4)
        restartDeckBPM = Array(repeating: "", count: 4)
        liveDeckTitles = Array(repeating: "", count: 4)
        let defaults = UserDefaults.standard
        ["calibrationWizard.initialDeckBPM", "calibrationWizard.changedDeckBPM",
         "calibrationWizard.restartDeckBPM", "calibrationWizard.liveDeckTitles"].forEach {
            defaults.removeObject(forKey: $0)
        }
    }

    private func synchronizeWizardVersion() {
        guard let detectedVersion = model.rekordboxVersion, !detectedVersion.isEmpty else { return }
        guard wizardRekordboxVersion != detectedVersion else { return }
        let previousVersion = wizardRekordboxVersion
        resetWizardForSchemaTwo()
        wizardRekordboxVersion = detectedVersion
        model.scannerMessage = previousVersion.isEmpty
            ? "Calibration is ready for Rekordbox \(detectedVersion)."
            : "The previous Rekordbox \(previousVersion) calibration context was cleared. Calibration is ready for Rekordbox \(detectedVersion)."
    }

    private var stepHeading: some View {
        HStack(alignment: .top, spacing: 18) {
            Text("STEP \(stage)")
                .font(.title2.bold())
                .foregroundStyle(.white)
                .padding(.horizontal, 18).padding(.vertical, 10)
                .background(Color.green, in: Capsule())
            VStack(alignment: .leading, spacing: 7) {
                Text(stageTitle).font(.largeTitle.bold())
                Text(stageDescription).font(.title3).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var stageTitle: String {
        switch stage {
        case 1: return "Identify the installed version"
        case 2: return "Identify the memory structures"
        case 3: return "Confirm paths after restarting Rekordbox"
        case 4: return "Confirm the Master Deck Index"
        case 5: return "Discover and validate TrackInfo"
        case 6: return "Discover and validate ANLZ paths"
        case 7: return "Confirm every value required by OSC"
        default: return "Save Offset"
        }
    }

    private var stageDescription: String {
        switch stage {
        case 1: return "Detect the installed Rekordbox version and verify that memory access is available."
        case 2: return "Find the Master BPM and every deck BPM in two scans, then confirm the associated playback positions."
        case 3: return "Restart Rekordbox, rescan the complete saved pointer list and validate the surviving path against live BPM values."
        case 4: return "Review the Master Deck Index found in Step 2 and validated during the shared Rekordbox restart in Step 3."
        case 5: return "Follow changing track titles, save the complete pointer list and validate one common structure across all four decks."
        case 6: return "Follow changing .DAT paths, parse their ANLZ data and validate one common structure across all four decks."
        case 7: return "Compare each live value with Rekordbox and explicitly confirm all 17 required fields."
        default: return "Review the automatically generated offset entry and save it for this Rekordbox version."
        }
    }

    @ViewBuilder private var stageContent: some View {
        switch stage {
        case 1: stageOne
        case 2: stageTwo
        case 3: stageThree
        case 4: stageFour
        case 5: stageFive
        case 6: stageSix
        case 7: stageSeven
        default: stageEight
        }
    }

    private var calibrationResultsPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Detailed test results").font(.title3.bold())
                Spacer()
                Text("Live calibration status").font(.caption).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16).padding(.top, 16)
            Divider()
            ScrollView {
                LazyVStack(spacing: 2) {
                    let masterPath = model.validatedMasterBPMPath.isEmpty ? model.rustStablePointerPath : model.validatedMasterBPMPath
                    let masterAddress = model.validatedMasterBPMAddress.isEmpty ? model.rustLivePointerAddress : model.validatedMasterBPMAddress
                    let masterValue = model.validatedMasterBPMValue.isEmpty ? model.rustLivePointerValue : model.validatedMasterBPMValue
                    compactResultRow(
                        scope: "Master", field: "current bpm", value: masterValue,
                        path: masterPath, address: masterAddress,
                        state: !masterPath.isEmpty && masterAddress != "unreadable" ? 2 : (model.validatedMasterBPMAddress == "unreadable" ? 0 : 1)
                    )
                    compactFieldRow(scope: "Master", field: "master_index", deck: 0)
                    ForEach(1...4, id: \.self) { deck in
                        compactFieldRow(scope: "Deck \(deck)", field: "current_bpm", deck: deck)
                        compactFieldRow(scope: "Deck \(deck)", field: "sample_position", deck: deck)
                        compactFieldRow(scope: "Deck \(deck)", field: "track_info", deck: deck)
                        compactFieldRow(scope: "Deck \(deck)", field: "anlz_path", deck: deck)
                    }
                }
                .padding(.horizontal, 10).padding(.bottom, 12)
            }
        }
        .background(Color.primary.opacity(0.025))
    }

    @ViewBuilder private func compactFieldRow(scope: String, field: String, deck: Int) -> some View {
        if let item = model.templateFields.first(where: { $0.deck == deck && $0.field == field }) {
            compactResultRow(
                scope: scope, field: field.replacingOccurrences(of: "_", with: " "),
                value: item.candidate ? item.value : rejectionReason(for: item),
                path: displayPath(for: item), address: item.address, state: item.candidate ? 2 : 0
            )
        } else {
            let deckIndex = max(0, deck - 1)
            if deck > 0, let resolved = discoveredDeckField(field: field, deck: deck) {
                compactResultRow(
                    scope: scope, field: field.replacingOccurrences(of: "_", with: " "),
                    value: resolved.value, path: resolved.path, address: resolved.address, state: 2
                )
            } else if field == "master_index", !model.masterIndexStablePointerPath.isEmpty {
                compactResultRow(scope: scope, field: "master index", value: "Validated",
                                 path: model.masterIndexStablePointerPath, address: model.masterIndexAddress, state: 2)
            } else {
            let discovered: Bool = {
                switch field {
                case "master_index": return !model.masterIndexStablePointerPath.isEmpty
                case "current_bpm": return deck > 0 && deckIndex < model.blindDeckBPMCandidates.count && !model.blindDeckBPMCandidates[deckIndex].isEmpty
                case "sample_position": return deck > 0 && deckIndex < model.blindDeckPositionMoving.count && model.blindDeckPositionMoving[deckIndex] && model.blindDeckPositionPaused[deckIndex]
                default: return false
                }
            }()
            let value: String = field == "master_index" ? model.masterIndexStablePointerPath : (discovered ? "Discovered" : "To do")
            compactResultRow(scope: scope, field: field.replacingOccurrences(of: "_", with: " "), value: value, path: "", address: "", state: discovered ? 2 : 1)
            }
        }
    }

    private func discoveredDeckField(field: String, deck: Int) -> (value: String, path: String, address: String)? {
        guard field == "current_bpm" || field == "sample_position",
              (1...4).contains(deck), !model.selectedCommonDeckPath.isEmpty else { return nil }
        let fields = model.selectedCommonDeckPath.components(separatedBy: "\t")
        guard let root = fields.first(where: { $0.hasPrefix("root+0x") }),
              let rawOffsets = fields.first(where: { $0.hasPrefix("offsets=") })?.dropFirst("offsets=".count),
              let selectorIndex = fields.first(where: { $0.hasPrefix("selector_index=") }).flatMap({ Int($0.dropFirst("selector_index=".count)) }),
              let rawAddress = fields.first(where: { $0.hasPrefix("deck\(deck)=") }).map({ String($0.dropFirst("deck\(deck)=".count)) }) else { return nil }
        var offsets = rawOffsets.split(separator: " ").map(String.init)
        let selectors = ["0", "8", "10", "18"]
        if offsets.indices.contains(selectorIndex) { offsets[selectorIndex] = selectors[deck - 1] }
        var address = rawAddress
        if field == "sample_position", !offsets.isEmpty {
            let old = Int(offsets[offsets.count - 1], radix: 16) ?? 0
            offsets[offsets.count - 1] = "120"
            if let numeric = Int(rawAddress.replacingOccurrences(of: "0x", with: ""), radix: 16) {
                address = String(format: "0x%X", numeric - old + 0x120)
            }
        }
        let value = model.commonDeckLiveValues.indices.contains(deck - 1) && !model.commonDeckLiveValues[deck - 1].isEmpty
            ? model.commonDeckLiveValues[deck - 1] : "Resolved"
        return (value, "\(root) \(offsets.joined(separator: " "))", address)
    }

    private func compactResultRow(scope: String, field: String, value: String, path: String, address: String, state: Int) -> some View {
        HStack(spacing: 8) {
            Image(systemName: state == 2 ? "checkmark.circle.fill" : (state == 0 ? "xmark.circle.fill" : "circle"))
                .foregroundStyle(state == 2 ? Color.green : (state == 0 ? Color.red : Color.secondary))
                .frame(width: 18)
            Text(scope).font(.caption.bold()).frame(width: 54, alignment: .leading)
            Text(field).font(.caption).frame(width: 88, alignment: .leading)
            VStack(alignment: .leading, spacing: 1) {
                Text(value.isEmpty ? (state == 1 ? "To do" : "No value") : value)
                    .font(.caption).foregroundStyle(state == 0 ? Color.red : Color.primary).lineLimit(1)
                if !path.isEmpty || !address.isEmpty {
                    Text([path.isEmpty ? nil : "Path: \(path)", address.isEmpty ? nil : "Address: \(address)"].compactMap { $0 }.joined(separator: " · "))
                        .font(.system(size: 9.5, design: .monospaced)).foregroundStyle(.secondary).lineLimit(1).textSelection(.enabled)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 6).padding(.vertical, 4)
        .background(state == 0 ? Color.red.opacity(0.035) : Color.clear, in: RoundedRectangle(cornerRadius: 6))
    }

    private var stageOne: some View {
        VStack(alignment: .leading, spacing: 18) {
            if !model.hasRekordboxMemoryAccess {
                GroupBox {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: model.isRekordboxRunning ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .font(.title2)
                            .foregroundStyle(model.isRekordboxRunning ? .orange : .green)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(model.isRekordboxRunning ? "Quit Rekordbox before re-signing" : "Rekordbox is closed — re-signing is available")
                                .font(.title3.bold())
                            Text(model.isRekordboxRunning
                                 ? "Rekordbox must be completely closed before its signature can be changed. Quit Rekordbox, then click Validate Installation and Memory Access again."
                                 : "Keep Rekordbox closed, click Re-sign Rekordbox, and complete the authorization request in Terminal. The Terminal window will close automatically when the script finishes.")
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(6)
                }
            }
            Text("Click Validate to inspect the Rekordbox installation before continuing.").font(.body)
            activityButton("Validate Installation and Memory Access", id: "validate-installation") {
                model.refreshRekordboxStatus()
                stage1Checked = true
            }
            .controlSize(.large)
            if stage1Checked {
                resultRow("Installed version", model.rekordboxVersion ?? "Not detected", model.rekordboxVersion != nil)
                resultRow("Memory access", model.hasRekordboxMemoryAccess ? "Available" : model.memoryAccessDetail, model.hasRekordboxMemoryAccess)
                if !model.hasRekordboxMemoryAccess {
                    HStack(spacing: 12) {
                        Button("Re-sign Rekordbox") { confirmResigning = true }
                            .disabled(model.isRekordboxRunning || model.rekordboxPath == nil)
                        if model.isRekordboxRunning {
                            Label("Quit Rekordbox completely to enable re-signing.", systemImage: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                                .font(.headline)
                        } else if model.rekordboxPath == nil {
                            Label("Rekordbox must be installed before it can be re-signed.", systemImage: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                        }
                    }
                }
            }
        }
    }

    private var stageTwo: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 10) {
                passBadge(1, "Initial scan", discoveryPass >= 1)
                passBadge(2, "Confirmation scan", discoveryPass >= 2)
                passBadge(3, "Retained paths", discoveryPass >= 3)
            }
            if discoveryPass == 1 { initialScanPanel }
            else if discoveryPass == 2 { confirmationScanPanel }
            else { retainedPathsPanel }
        }
    }

    private var initialScanPanel: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("First scan — enter the four current deck BPM values and select the Master deck. One scan captures every required Float candidate set.").font(.title3.bold())
            ForEach(0..<4, id: \.self) { deck in
                HStack(spacing: 14) {
                    resultIcon(model.blindDeckBPMCaptured[deck])
                    Text("Deck \(deck + 1) BPM").font(.headline).frame(width: 170, alignment: .leading)
                    TextField("Current BPM", text: $initialDeckBPM[deck]).frame(width: 150)
                    if model.blindDeckBPMCaptured[deck] {
                        Text("\(model.blindDeckBPMCandidates[deck].count) candidates").foregroundStyle(.secondary)
                    }
                }
            }
            HStack(spacing: 14) {
                Image(systemName: "crown.fill").foregroundStyle(.yellow).frame(width: 18)
                Text("Master deck").font(.headline).frame(width: 170, alignment: .leading)
                Picker("Master deck", selection: $masterDeckIndex) {
                    ForEach(0..<4, id: \.self) { Text("Deck \($0 + 1)").tag($0) }
                }.frame(width: 145)
                Text(initialDeckBPM[masterDeckIndex].isEmpty ? "Its BPM is entered above" : "BPM \(initialDeckBPM[masterDeckIndex])")
                    .foregroundStyle(.secondary)
            }
            HStack {
                Text("Tolerance").font(.headline)
                TextField("0.01", text: $tolerance).frame(width: 90)
                Spacer()
                activityButton(model.deck1InitialCaptured ? "Scan All Again" : "Scan Master and All Decks", id: "scan-all-initial", disabled: initialDeckBPM.contains(where: { Float($0.replacingOccurrences(of: ",", with: ".")) == nil })) {
                    model.scanInitialBPMBatch(values: initialDeckBPM, masterDeck: masterDeckIndex, toleranceText: tolerance)
                }
                Button("Continue to Confirmation Scan") { discoveryPass = 2 }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                    .disabled(!initialScanComplete)
            }
        }
    }

    private var confirmationScanPanel: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Second scan — first set Deck 2 as the Master deck in Rekordbox. Then change only the Deck 1 pitch and filter its retained addresses. Decks 2–4 otherwise remain unchanged and will validate the common root automatically.").font(.title3.bold())
            bpmScanRow("New Master BPM", text: $masterChangedBPM, complete: model.deck1BPMFiltered) {
                model.scanMemory(for: masterChangedBPM, toleranceText: tolerance, deck: 1, verification: true)
            }
            if masterDeckIndex == 0 && !changedDeckBPM[0].isEmpty {
                Button("Use the New Deck 1 BPM for Master") { masterChangedBPM = changedDeckBPM[0] }
            }
            bpmScanRow("New Deck 1 BPM", text: $changedDeckBPM[0], complete: !model.blindDeckBPMCandidates[0].isEmpty) {
                model.scanBlindDeckBPM(deck: 0, valueText: changedDeckBPM[0], toleranceText: tolerance, initial: false)
            }
            ForEach(1..<4, id: \.self) { deck in
                HStack(spacing: 14) {
                    resultIcon(!model.blindDeckBPMCandidates[deck].isEmpty)
                    Text("Deck \(deck + 1) BPM").font(.headline).frame(width: 170, alignment: .leading)
                    Text("Initial candidates retained for common-root validation")
                        .foregroundStyle(.secondary)
                }
            }
            HStack {
                Button("Back to Initial Scan") { discoveryPass = 1 }
                Spacer()
                Button("Review Retained Paths") { discoveryPass = 3 }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                    .disabled(!secondScanComplete)
            }
        }
    }

    private var retainedPathsPanel: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Retained paths and playback-position confirmation").font(.title3.bold())
            Text("For each deck, play only that deck and observe movement. Then pause it and confirm that the same position remains stable.")
                .font(.body).foregroundStyle(.secondary)
            ForEach(0..<4, id: \.self) { deck in
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        resultIcon(model.blindDeckPositionMoving[deck] && model.blindDeckPositionPaused[deck])
                        Text("Deck \(deck + 1)").font(.headline).frame(width: 80, alignment: .leading)
                        Text("\(model.blindDeckBPMCandidates[deck].count) retained")
                        Text(model.blindDeckBPMCandidates[deck].joined(separator: ", "))
                            .font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                    }
                    HStack {
                        activityButton("Observe While Playing", id: "observe-playing-\(deck)", disabled: model.blindDeckBPMCandidates[deck].isEmpty) { model.observeBlindDeckPosition(deck: deck, shouldMove: true) }
                        resultRow("Movement", model.blindDeckPositionMoving[deck] ? "Confirmed" : "Waiting", model.blindDeckPositionMoving[deck])
                        activityButton("Observe While Paused", id: "observe-paused-\(deck)", disabled: !model.blindDeckPositionMoving[deck]) { model.observeBlindDeckPosition(deck: deck, shouldMove: false) }
                        resultRow("Pause", model.blindDeckPositionPaused[deck] ? "Confirmed" : "Waiting", model.blindDeckPositionPaused[deck])
                    }
                }
                Divider()
            }
            VStack(alignment: .leading, spacing: 10) {
                Text("Save the complete Deck 1 pointer list").font(.title3.bold())
                Text("Deck 1’s filtered dynamic address becomes the target of the documented pointer scan. The common 0/8/10/18 structure will only be tested after restart rescans.")
                    .font(.body).foregroundStyle(.secondary)
                HStack {
                    activityButton("Save Complete Deck 1 Pointer List", id: "save-deck-pointer-list", disabled: !structuresComplete, action: model.scanCompleteDeckStructurePointerList)
                    if model.deckStructurePointerListPath.isEmpty {
                        Text("No Deck 1 pointer list saved").foregroundStyle(.orange)
                    } else {
                        Label("\(model.deckStructurePointerPathCount) complete paths saved", systemImage: "checkmark.seal.fill")
                            .foregroundStyle(.green).font(.system(.body, design: .monospaced))
                    }
                }
            }
            Divider()
            GroupBox("Identify the Master Deck Index before restarting") {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Select Deck 1 as Master and capture memory. Then select Decks 2, 3 and 4 in order. After the fourth comparison, the complete Master Index pointer list is saved automatically for Step 3.")
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    HStack {
                        activityButton("1. Deck 1 is Master", id: "step2-master-index-1", prominent: model.masterIndexSnapshotPath.isEmpty, action: model.captureMasterIndexDeck1)
                        activityButton("2. Deck 2 is Master", id: "step2-master-index-2", disabled: model.masterIndexSnapshotPath.isEmpty, prominent: false) { model.filterMasterIndex(masterDeck: 2) }
                        activityButton("3. Deck 3 is Master", id: "step2-master-index-3", disabled: model.masterIndexCandidatePath.isEmpty, prominent: false) { model.filterMasterIndex(masterDeck: 3) }
                        activityButton("4. Deck 4 is Master", id: "step2-master-index-4", disabled: model.masterIndexCandidatePath.isEmpty, prominent: false) { model.filterMasterIndex(masterDeck: 4) }
                    }
                    resultRow("Master Index pointer list", model.masterIndexPointerListPath.isEmpty ? "Not saved" : "\(model.masterIndexPointerPathCount) complete paths saved", !model.masterIndexPointerListPath.isEmpty)
                }.padding(6)
            }
            Divider()
            HStack {
                Button("Back to Confirmation Scan") { discoveryPass = 2 }
                Button("Restart with New Initial BPM Values") { discoveryPass = 1 }
                Spacer()
                if model.rustPointerListPath.isEmpty {
                    activityButton("Save Complete Pointer List", id: "save-master-pointer-list", disabled: !structuresComplete, action: model.scanCompleteMasterPointerList)
                } else {
                    Label("Complete pointer list saved", systemImage: "checkmark.seal.fill").foregroundStyle(.green)
                }
            }
        }
    }

    private var stageThree: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Restart Rekordbox before each rescan. The complete pointer lists saved in Step 2 are filtered against the new live values; no new or capped path sample is created.").font(.title3.bold())
            Text("Deck structure pointer list").font(.title3.bold())
            resultRow("Saved Deck 1 pointer list", model.deckStructurePointerListPath.isEmpty ? "Missing" : model.deckStructurePointerListPath, !model.deckStructurePointerListPath.isEmpty)
            HStack {
                ForEach(0..<4, id: \.self) { deck in
                    TextField("Deck \(deck + 1) BPM", text: $restartDeckBPM[deck]).frame(width: 145)
                }
            }
            HStack {
                activityButton("Rescan Complete Deck 1 List", id: "rescan-deck-list", disabled: model.deckStructurePointerListPath.isEmpty || restartDeckBPM[0].isEmpty) {
                    model.rescanDeckStructurePointerList(deck1BPM: restartDeckBPM[0], toleranceText: tolerance)
                }
                Text("\(model.deckStructurePointerPathCount) surviving paths after \(model.deckStructurePointerRescanCount) restart rescan(s)")
            }
            HStack {
                activityButton("Test Surviving Paths Against Four Decks", id: "test-four-decks", disabled: model.deckStructurePointerRescanCount == 0 || restartDeckBPM.contains(where: { $0.isEmpty })) {
                    model.analyzeCommonDeckPaths(bpmTexts: restartDeckBPM, toleranceText: tolerance)
                }
                Text(model.commonDeckRoots.isEmpty ? "No common path selected" : "\(model.commonDeckRoots.count) matching common path(s)")
            }
            resultRow("Retained complete common path", model.selectedCommonDeckPath.isEmpty ? "Not uniquely identified" : model.selectedCommonDeckPath, !model.selectedCommonDeckPath.isEmpty)
            Text("Common-path restart validation: \(model.commonDeckRootValidationCount >= 1 ? "Complete" : "Required")")
                .font(.headline)
                .foregroundStyle(model.commonDeckRootValidationCount >= 1 ? Color.green : Color.orange)
            Divider()
            Text("Master BPM path").font(.title3.bold())
            resultRow("Saved pointer list", model.rustPointerListPath.isEmpty ? "Missing" : model.rustPointerListPath, !model.rustPointerListPath.isEmpty)
            HStack {
                TextField("Current Master BPM", text: $restartMasterBPM).frame(width: 190)
                activityButton("Rescan Complete List", id: "rescan-master-list", disabled: restartMasterBPM.isEmpty || model.rustPointerListPath.isEmpty) {
                    model.rescanMasterPointerList(valueText: restartMasterBPM, toleranceText: tolerance)
                }
                Text("\(model.rustPointerPathCount) surviving paths after \(model.rustPointerRescanCount) rescans")
            }
            if model.rustStablePointerPath.isEmpty
                && model.rustPointerRescanCount >= 2
                && (!model.rustBestPointerPath.isEmpty || model.isMonitoringPointer) {
                Divider()
                Text("Live validation").font(.title3.bold())
                Text("Start the monitor, verify that Memory BPM matches Rekordbox, then confirm it. Change the Master deck pitch to a clearly different BPM and confirm the second matching value.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                HStack {
                    Button(model.isMonitoringPointer ? "Stop Live Monitor" : "Start Live Monitor") {
                        if model.isMonitoringPointer { model.stopPointerMonitor() } else { model.startPointerMonitor() }
                    }.buttonStyle(.borderedProminent)
                    Text("Memory BPM: \(model.rustLivePointerValue.isEmpty ? "—" : model.rustLivePointerValue)")
                        .font(.title2.monospacedDigit().bold())
                    Button("This Value Matches Rekordbox", action: model.confirmLivePointerValueMatchesRekordbox)
                        .disabled(!model.isMonitoringPointer || model.rustLivePointerValue.isEmpty)
                    Text("\(model.rustConfirmedLiveValueCount)/2 values confirmed")
                }
            }
            resultRow("Stable path", model.rustStablePointerPath.isEmpty ? "Not yet validated" : model.rustStablePointerPath, !model.rustStablePointerPath.isEmpty)
            if !model.masterIndexPointerListPath.isEmpty {
                Divider()
                Text("Master Deck Index path").font(.title3.bold())
                Text("This uses the same Rekordbox restart. Select the current Master deck below, then rescan the complete list saved in Step 2.")
                    .foregroundStyle(.secondary)
                HStack {
                    Picker("Current Master deck", selection: $masterDeckIndex) {
                        ForEach(0..<4, id: \.self) { Text("Deck \($0 + 1)").tag($0) }
                    }.frame(width: 190)
                    activityButton("Rescan Master Index List", id: "step3-rescan-master-index", action: { model.rescanMasterIndexPointerList(masterDeck: masterDeckIndex + 1) })
                }
                resultRow("Stable Master Index path", model.masterIndexStablePointerPath.isEmpty ? "Not yet validated" : model.masterIndexStablePointerPath, !model.masterIndexStablePointerPath.isEmpty)
            }
        }
    }

    private var stageFour: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("The Master Deck Index tells OSC which deck is currently Master. Rekordbox stores the exact values Deck 1 = 0, Deck 2 = 1, Deck 3 = 2 and Deck 4 = 3.")
                .font(.title3.bold()).fixedSize(horizontal: false, vertical: true)
            Text("Its complete pointer list was created alongside the BPM structures in Step 2 and checked during the same Rekordbox restart used in Step 3. No additional restart is required here.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            resultRow("Master BPM path", model.rustStablePointerPath.isEmpty ? "Missing" : model.rustStablePointerPath, !model.rustStablePointerPath.isEmpty)
            resultRow("Four-deck structure", model.selectedCommonDeckPath.isEmpty ? "Missing" : model.selectedCommonDeckPath, !model.selectedCommonDeckPath.isEmpty)
            resultRow("Master Deck Index path", model.masterIndexStablePointerPath.isEmpty ? "Missing" : model.masterIndexStablePointerPath, !model.masterIndexStablePointerPath.isEmpty)
            if !model.masterIndexStablePointerPath.isEmpty {
                Label("Master Deck Index identified and restart-validated", systemImage: "checkmark.seal.fill")
                    .font(.title3.bold()).foregroundStyle(.green)
            }
        }
    }

    private func rejectionReason(for item: OffsetTemplateField) -> String {
        if item.address == "not_discovered" { return item.value }
        if item.address == "unreadable" { return "The pointer path could not be resolved in this Rekordbox process." }
        if item.value.isEmpty { return "The path resolved, but no readable value was found." }
        switch item.field {
        case "master_index": return "The value is not a valid Master deck index from 0 to 3: \(item.value)"
        case "current_bpm": return "The value is not a plausible live BPM: \(item.value)"
        case "sample_position": return "The value is not a plausible sample position: \(item.value)"
        case "track_info": return "The resolved text does not contain valid track metadata: \(item.value)"
        case "anlz_path": return "The DAT/EXT analysis path or its parsed contents are invalid: \(item.value)"
        default: return "The live value failed validation: \(item.value)"
        }
    }

    private func displayPath(for item: OffsetTemplateField) -> String {
        guard item.field == "sample_position", item.path == "derived-from-confirmed-bpm-branch",
              let bpmPath = model.templateFields.first(where: { $0.deck == item.deck && $0.field == "current_bpm" })?.path else {
            return item.path
        }
        var components = bpmPath.split(separator: " ").map(String.init)
        if !components.isEmpty { components[components.count - 1] = "120" }
        return components.joined(separator: " ")
    }

    private var stageFive: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("TrackInfo discovery timeline").font(.title2.bold())
            Text("The local Structure Spider compares the four validated deck objects. It uses the nearest supported TrackInfo layout as a hypothesis, tests small common shifts, and stops at the first coherent set of four distinct live titles.").foregroundStyle(.secondary)
            timelineRow("1", "Compare the four deck structures", model.trackInfoCandidateCount > 0 ? "Complete" : "Waiting", model.trackInfoCandidateCount > 0)
            timelineRow("2", "Retain one coherent TrackInfo layout", model.anchoredTrackInfoPathCount > 0 ? "\(model.anchoredTrackInfoPathCount) paths saved" : "Waiting", model.anchoredTrackInfoPathCount > 0)
            timelineRow("3", "Validate after changing tracks", model.trackInfoPointerRescanCount > 0 ? "Complete" : (model.hasAnchoredTrackInfoPointerList ? "Human action required" : "Waiting for anchored paths"), model.trackInfoPointerRescanCount > 0)
            timelineRow("4", "Review four live titles", model.trackInfoFourDecksValidated ? "Validated" : "Waiting", model.trackInfoFourDecksValidated)
            if !model.hasAnchoredTrackInfoPointerList {
                activityButton("Start TrackInfo Discovery", id: "track-auto-first", action: model.scanAllTrackInfoStructures)
            } else if model.templateFields.filter({ $0.field == "track_info" && $0.candidate }).count != 4 {
                activityButton("Read the Candidate Titles", id: "track-read-candidates", action: model.analyzeCommonTrackInfoStructure)
            }
            if !model.scannerMessage.isEmpty { Text(model.scannerMessage).foregroundStyle(.secondary).textSelection(.enabled) }
            if model.templateFields.filter({ $0.field == "track_info" && $0.candidate }).count == 4 && !model.trackInfoFourDecksValidated {
                Text(model.trackInfoFirstObservedValues.isEmpty
                     ? "Compare the four titles displayed in Detailed test results with Decks 1–4 in Rekordbox."
                     : "Load a different track on every deck, then re-read the same four paths. No title entry is required.")
                    .font(.body.bold()).fixedSize(horizontal: false, vertical: true)
                if model.trackInfoFirstObservedValues.isEmpty {
                    Button("These Four Titles Match Rekordbox", action: model.confirmTrackInfoTitles)
                        .buttonStyle(.borderedProminent)
                } else if model.trackInfoPointerRescanCount == 1 {
                    activityButton("Tracks Changed — Re-read Same Paths", id: "track-reread-same-paths", action: model.rereadSelectedTrackInfoPaths)
                    Button("These Four New Titles Match Rekordbox", action: model.confirmTrackInfoTitles)
                        .buttonStyle(.borderedProminent)
                }
            }
            if model.trackInfoFourDecksValidated { resultRow("TrackInfo structure", model.trackInfoStablePointerPath, true) }
            HStack {
                if model.isScanningMemory {
                    Button("Cancel TrackInfo Search", role: .destructive, action: model.cancelPointerScan)
                }
                Spacer()
                Button("Restart Step 5", role: .destructive, action: model.resetTrackInfoDiscovery)
            }
        }
    }

    private var stageSix: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("ANLZ discovery timeline").font(.title2.bold())
            Text("Rust inventories readable and parsable .DAT paths, saves the complete pointer list, then validates newly discovered destinations after the tracks change. No old ANLZ root is used.").foregroundStyle(.secondary)
            timelineRow("1", "Inventory parsable DAT/EXT data", model.anlzCandidateCount > 0 ? "\(model.anlzCandidateCount) DAT paths" : "Waiting", model.anlzCandidateCount > 0)
            timelineRow("2", "Search for a new four-deck ANLZ root", model.anlzPointerPathCount == 4 ? "4 paths retained" : "Waiting", model.anlzPointerPathCount == 4)
            timelineRow("3", "Validate after changing the four tracks", model.anlzFourDecksValidated ? "Validated" : "Human action required", model.anlzFourDecksValidated)
            timelineRow("4", "Parse four live deck files", model.anlzFourDecksValidated ? "Validated" : "Waiting", model.anlzFourDecksValidated)
            if model.anlzPointerListPath.isEmpty {
                activityButton("Start ANLZ Discovery", id: "anlz-first", action: model.scanANLZPaths)
            } else if !model.anlzFourDecksValidated {
                Text("Load different analyzed tracks on the decks, then confirm once. Address discovery, list rescan and four-deck parsing run automatically.")
                    .font(.body.bold()).fixedSize(horizontal: false, vertical: true)
                activityButton("Tracks Changed — Validate", id: "anlz-filter", action: model.filterANLZPaths)
            }
            if model.isScanningMemory {
                HStack(spacing: 10) {
                    Text("ANLZ discovery is active").foregroundStyle(.secondary)
                    Spacer()
                    Button("Cancel ANLZ Search", role: .destructive, action: model.cancelPointerScan)
                }
            }
            if !model.scannerMessage.isEmpty { Text(model.scannerMessage).foregroundStyle(.secondary).textSelection(.enabled) }
            if model.anlzFourDecksValidated { resultRow("ANLZ structure",model.anlzStablePointerPath,true) }
        }
    }

    private func timelineRow(_ number: String, _ title: String, _ detail: String, _ complete: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: complete ? "checkmark.circle.fill" : (isWorking ? "circle.dotted" : "circle"))
                .foregroundStyle(complete ? Color.green : Color.secondary)
            Text(number).font(.headline).frame(width: 20)
            Text(title).font(.headline).frame(maxWidth: .infinity, alignment: .leading)
            Text(detail).foregroundStyle(complete ? Color.green : Color.secondary)
        }
        .padding(10).background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 9))
    }

    private var stageSeven: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Verify the current tracks and generate the offsets").font(.title2.bold())
            Text("Refresh reads only the paths discovered during this calibration. For ANLZ, the DAT/EXT path has no human-readable title: verification combines the current TrackInfo title on the same deck with successful DAT beatgrid and EXT phrase parsing.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Toggle("All Confirmed", isOn: Binding(
                get: {
                    let ids = Set(model.templateFields.filter(\.candidate).map(\.id))
                    return model.templateFields.count == 17
                        && ids.count == 17
                        && ids.isSubset(of: model.confirmedTemplateFieldIDs)
                },
                set: model.setAllTemplateFieldsConfirmed
            ))
            .toggleStyle(.checkbox)
            .font(.headline)
            .disabled(model.templateFields.count != 17 || !model.templateFields.allSatisfy(\.candidate) || isWorking)
            HStack {
                activityButton("Re-read the 17 Discovered Memory Paths", id: "refresh-live-values", action: model.refreshDiscoveredLiveValues)
                Text("\(model.confirmedTemplateFieldIDs.count) of 17 confirmed").font(.headline)
                Spacer()
                Button("Titles Do Not Match — Redo TrackInfo", role: .destructive) {
                    model.rejectCachedTrackInfoPaths()
                    stage = 5
                }
            }
            if !model.scannerMessage.isEmpty {
                Text(model.scannerMessage)
                    .foregroundStyle(model.scannerMessage.contains("17 discovered paths") ? Color.green : Color.secondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(model.templateFields) { item in
                HStack(spacing: 12) {
                    resultIcon(item.candidate)
                    Text(item.deck == 0 ? "Master" : "Deck \(item.deck)").frame(width: 70, alignment: .leading)
                    Text(item.field.replacingOccurrences(of: "_", with: " ")).frame(width: 120, alignment: .leading)
                    Text(stepSevenValue(for: item))
                        .font(.system(.body, design: .monospaced)).lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
                    Toggle("Confirmed", isOn: Binding(
                        get: { model.confirmedTemplateFieldIDs.contains(item.id) },
                        set: { model.setTemplateFieldConfirmed(item, confirmed: $0) }
                    )).toggleStyle(.checkbox).disabled(!item.candidate)
                }
                Divider()
            }
        }
        .onAppear {
            guard !stageSevenAutoRefreshStarted else { return }
            stageSevenAutoRefreshStarted = true
            model.refreshDiscoveredLiveValues()
        }
    }

    private func stepSevenValue(for item: OffsetTemplateField) -> String {
        guard item.field == "anlz_path" else { return item.value.isEmpty ? "No value" : item.value }
        let track = model.templateFields.first { $0.deck == item.deck && $0.field == "track_info" }?.value ?? ""
        let title = track.components(separatedBy: .newlines)
            .first(where: { $0.lowercased().hasPrefix("title:") })?
            .dropFirst("Title:".count).trimmingCharacters(in: .whitespaces) ?? "current Deck \(item.deck) track"
        let parts = item.value.components(separatedBy: " | ")
        let file = parts.first.map { URL(fileURLWithPath: $0).lastPathComponent } ?? "No DAT file"
        let evidence = parts.dropFirst().joined(separator: " | ")
        return "\(title) — \(file)" + (evidence.isEmpty ? "" : " — \(evidence)")
    }

    private var stageEight: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("All required paths are confirmed. Review the automatically generated entry, then save it in RKBX Link UI.").font(.title3.bold())
            HStack {
                activityButton("Save Offset", id: "save-offset", disabled: model.generatedOffsetsEntry.isEmpty, action: model.installGeneratedOffsetsFile)
                    .controlSize(.large)
                Button("Export a Copy…", action: model.exportGeneratedOffsetsFile)
                    .controlSize(.large).disabled(model.generatedOffsetsEntry.isEmpty)
            }
            Text("Save Offset updates the active data/offsets-macos file used by this application and creates a timestamped backup first. Export a Copy does not activate the version.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if !model.generatedOffsetsEntry.isEmpty {
                ScrollView(.horizontal) {
                    Text(model.generatedOffsetsEntry).font(.system(.body, design: .monospaced))
                        .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                }.frame(minHeight: 300)
            }
        }
        .onAppear {
            if model.templateReadyForGeneration && model.generatedOffsetsEntry.isEmpty {
                model.generateOffsetsEntry()
            }
        }
    }

    private var navigation: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !canContinue, let reason = navigationBlockingReason {
                Label(reason, systemImage: "info.circle.fill")
                    .foregroundStyle(.orange).font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Button("Back") { stage = max(1, stage - 1) }
                    .controlSize(.large).disabled(stage == 1 || isWorking)
                Spacer()
                if stage < 8 {
                    Button("Continue") { stage += 1 }
                        .buttonStyle(.borderedProminent).controlSize(.large)
                        .disabled(!canContinue || isWorking)
                }
            }
        }
    }

    private var navigationBlockingReason: String? {
        switch stage {
        case 1: return "Validate the Rekordbox version and memory access first."
        case 2: return "Complete the BPM scans, playback-position checks, and save both complete pointer lists."
        case 3:
            if model.selectedCommonDeckPath.isEmpty { return "One unique four-deck common path must be retained." }
            if model.commonDeckRootValidationCount < 1 { return "Validate the common deck path once after restarting Rekordbox." }
            if model.rustStablePointerPath.isEmpty { return "The Master BPM pointer path still requires validation." }
            if model.rustPointerRescanCount < 1 { return "Rescan the complete Master BPM pointer list once after restart." }
            return nil
        case 4:
            if model.masterIndexStablePointerPath.isEmpty { return "The Master Deck Index must be validated during the shared Step 3 restart." }
            if model.rustStablePointerPath.isEmpty { return "The Master BPM path from Step 3 is missing." }
            if model.selectedCommonDeckPath.isEmpty { return "The four-deck structure from Step 3 is missing." }
            return nil
        case 5: return "Validate one live TrackInfo structure for every deck."
        case 6: return "Validate one readable ANLZ path for every deck."
        case 7: return "Confirm all 17 live OSC fields before generating offsets."
        default: return nil
        }
    }

    private var canContinue: Bool {
        switch stage {
        case 1: return stage1Checked && model.rekordboxVersion != nil && model.hasRekordboxMemoryAccess
        case 2: return liveStageTwoComplete || durableStageTwoComplete
        case 3: return liveStageThreeComplete || durableStageThreeComplete
        case 4: return durableStageFourComplete
        case 5: return durableStageFiveComplete
        case 6: return durableStageSixComplete
        case 7: return model.templateReadyForGeneration
        default: return false
        }
    }

    private var liveStageTwoComplete: Bool {
        discoveryPass == 3 && structuresComplete
            && !model.deckStructurePointerListPath.isEmpty
            && !model.rustPointerListPath.isEmpty
            && !model.masterIndexPointerListPath.isEmpty
    }

    /// A later-stage artifact is also proof that an earlier wizard stage was
    /// completed. This prevents navigation from being blocked merely because
    /// process-local scan flags were intentionally discarded after restart.
    private var durableStageTwoComplete: Bool {
        let fourDeckBPMPaths = model.templateFields.filter { $0.field == "current_bpm" && $0.candidate }.count == 4
        return (!model.selectedCommonDeckPath.isEmpty && !model.deckStructurePointerListPath.isEmpty)
            || fourDeckBPMPaths
            || !model.masterIndexStablePointerPath.isEmpty
            || model.trackInfoFourDecksValidated
            || model.anlzFourDecksValidated
    }

    private var liveStageThreeComplete: Bool {
        !model.rustStablePointerPath.isEmpty
            && model.rustPointerRescanCount >= 1
            && !model.selectedCommonDeckPath.isEmpty
            && model.commonDeckRootValidationCount >= 1
            && !model.masterIndexStablePointerPath.isEmpty
    }

    private var durableStageThreeComplete: Bool {
        let fourDeckBPMPaths = model.templateFields.filter { $0.field == "current_bpm" && $0.candidate }.count == 4
        return (!model.rustStablePointerPath.isEmpty && !model.selectedCommonDeckPath.isEmpty && fourDeckBPMPaths)
            || !model.masterIndexStablePointerPath.isEmpty
            || model.trackInfoFourDecksValidated
            || model.anlzFourDecksValidated
    }

    private var durableStageFourComplete: Bool {
        return (!model.masterIndexStablePointerPath.isEmpty
                && !model.rustStablePointerPath.isEmpty
                && !model.selectedCommonDeckPath.isEmpty)
            || model.trackInfoFourDecksValidated
            || model.anlzFourDecksValidated
    }

    private var durableStageFiveComplete: Bool {
        model.trackInfoFourDecksValidated && model.trackInfoPointerRescanCount >= 2
    }

    private var durableStageSixComplete: Bool {
        let fourANLZPaths = model.templateFields.filter { $0.field == "anlz_path" && $0.candidate }.count == 4
        return model.anlzFourDecksValidated && fourANLZPaths
    }

    private func startTreatment(_ id: String, action: @escaping () -> Void) {
        operationStartedAt = Date()
        activeTreatment = id
        model.pointerScanProgress = ""
        // Defer the operation by one run-loop turn so SwiftUI can render the
        // activity indicator before a synchronous process launch or probe.
        DispatchQueue.main.async {
            action()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                if !isWorking && activeTreatment == id { activeTreatment = nil }
            }
        }
    }

    private func saveWizardArrays() {
        let defaults = UserDefaults.standard
        if let data = try? JSONEncoder().encode(initialDeckBPM) { defaults.set(data, forKey: "calibrationWizard.initialDeckBPM") }
        if let data = try? JSONEncoder().encode(changedDeckBPM) { defaults.set(data, forKey: "calibrationWizard.changedDeckBPM") }
        if let data = try? JSONEncoder().encode(restartDeckBPM) { defaults.set(data, forKey: "calibrationWizard.restartDeckBPM") }
        if let data = try? JSONEncoder().encode(liveDeckTitles) { defaults.set(data, forKey: "calibrationWizard.liveDeckTitles") }
    }

    private func restoreWizardArrays() {
        let defaults = UserDefaults.standard
        func restored(_ key: String) -> [String]? {
            guard let data = defaults.data(forKey: key), let values = try? JSONDecoder().decode([String].self, from: data), values.count == 4 else { return nil }
            return values
        }
        if let values = restored("calibrationWizard.initialDeckBPM") { initialDeckBPM = values }
        if let values = restored("calibrationWizard.changedDeckBPM") { changedDeckBPM = values }
        if let values = restored("calibrationWizard.restartDeckBPM") { restartDeckBPM = values }
        if let values = restored("calibrationWizard.liveDeckTitles") { liveDeckTitles = values }
    }

    @ViewBuilder private func activityButton(_ title: String, id: String, disabled: Bool = false, prominent: Bool = true, action: @escaping () -> Void) -> some View {
        let button = Button {
            startTreatment(id, action: action)
        } label: {
            Text(title)
        }
        .disabled(disabled || isWorking || activeTreatment != nil)
        .opacity((disabled || (activeTreatment != nil && activeTreatment != id)) ? 0.45 : 1)
        HStack(spacing: 8) {
            if prominent { button.buttonStyle(.borderedProminent) }
            else { button.buttonStyle(.bordered) }
            if activeTreatment == id {
                ProgressView().controlSize(.small).tint(.secondary)
            }
        }
    }

    private func bpmScanRow(_ title: String, text: Binding<String>, complete: Bool, action: @escaping () -> Void) -> some View {
        HStack(spacing: 14) {
            resultIcon(complete)
            Text(title).font(.headline).frame(width: 170, alignment: .leading)
            TextField("BPM", text: text).frame(width: 130)
            activityButton(complete ? "Scan Again" : "Scan", id: "bpm-\(title)", disabled: text.wrappedValue.isEmpty, action: action)
        }
    }

    private func resultRow(_ label: String, _ value: String, _ valid: Bool) -> some View {
        HStack(spacing: 10) {
            resultIcon(valid)
            Text(label).font(.headline)
            Text(value).font(.body).foregroundStyle(valid ? Color.primary : Color.orange)
                .textSelection(.enabled)
        }
    }

    private func resultIcon(_ valid: Bool) -> some View {
        Image(systemName: valid ? "checkmark.circle.fill" : "circle")
            .font(.title3).foregroundStyle(valid ? Color.green : Color.secondary)
    }

    private func passBadge(_ number: Int, _ text: String, _ active: Bool) -> some View {
        HStack {
            Text("\(number)").font(.headline).frame(width: 28, height: 28)
                .background(active ? Color.green : Color.secondary.opacity(0.2), in: Circle())
                .foregroundStyle(active ? .white : .secondary)
            Text(text).font(.headline)
        }.padding(.trailing, 18)
    }

    private var workingOverlay: some View {
        ZStack {
            Color.black.opacity(0.18).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text(operationProgress.title).font(.headline)
                }
                Text(operationProgress.message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let fraction = operationProgress.fraction {
                    ProgressView(value: fraction)
                } else {
                    ProgressView()
                }
                if !operationProgress.rows.isEmpty {
                    Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 5) {
                        ForEach(operationProgress.rows, id: \.0) { row in
                            GridRow {
                                Text(row.0).foregroundStyle(.secondary)
                                Text(row.1).font(.system(.callout, design: .monospaced).bold())
                            }
                        }
                    }
                }
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text("Elapsed: \(max(0, Int(context.date.timeIntervalSince(operationStartedAt)))) s")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 18)
            .frame(width: 420)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).stroke(Color.accentColor.opacity(0.7), lineWidth: 1) }
            .shadow(radius: 20)
        }
    }

    private struct OperationProgress {
        let title: String
        let message: String
        let fraction: Double?
        let rows: [(String, String)]
    }

    private var operationProgress: OperationProgress {
        if model.isSigningRekordbox {
            return OperationProgress(
                title: "Re-signing Rekordbox",
                message: model.signingMessage ?? "Complete the authorization request in Terminal.",
                fraction: nil,
                rows: []
            )
        }

        let lines = model.pointerScanProgress.components(separatedBy: .newlines).reversed()
        if let line = lines.first(where: { $0.hasPrefix("RKBX_POINTER_STAGE\t") }) {
            let values = progressFields(line)
            let depth = Int(values["depth"] ?? "")
            return OperationProgress(
                title: "Building the complete pointer list",
                message: "The pointer scanner is following every documented path and writing the complete list.",
                fraction: depth.map { min(1, Double($0) / 4.0) },
                rows: [
                    ("Level", depth.map { "\($0) / 4" } ?? "—"),
                    ("Targets", values["targets"] ?? "—"),
                    ("References", values["references"] ?? "—")
                ]
            )
        }
        if let line = lines.first(where: { $0.hasPrefix("RKBX_TRACKINFO_FORWARD_STAGE\t") }) {
            let values = progressFields(line)
            let depth = Int(values["depth"] ?? "")
            return OperationProgress(
                title: "Discovering TrackInfo paths",
                message: "Searching outward from the validated Deck 1 structure.",
                fraction: depth.map { min(1, Double($0) / 5.0) },
                rows: [
                    ("Depth", depth.map { "\($0) / 5" } ?? "—"),
                    ("Branches queued", values["states"] ?? "—"),
                    ("Candidates", values["deck1_candidates"] ?? "—")
                ]
            )
        }
        if let line = lines.first(where: { $0.hasPrefix("RKBX_ANCHORED_STAGE\t") }) {
            let values = progressFields(line)
            return OperationProgress(
                title: "Anchoring memory paths",
                message: "Testing reverse references against the confirmed live deck object.",
                fraction: nil,
                rows: [
                    ("Depth", values["depth"] ?? "—"),
                    ("Targets", values["targets"] ?? "—"),
                    ("States", values["states"] ?? "—"),
                    ("Anchored", values["anchored"] ?? "—")
                ]
            )
        }
        return OperationProgress(
            title: "Operation in progress",
            message: model.scannerMessage.isEmpty ? "Please wait while Rekordbox memory is being processed." : model.scannerMessage,
            fraction: nil,
            rows: []
        )
    }

    private func progressFields(_ line: String) -> [String: String] {
        Dictionary(uniqueKeysWithValues: line.split(separator: "\t").dropFirst().compactMap { field in
            guard let separator = field.firstIndex(of: "=") else { return nil }
            return (String(field[..<separator]), String(field[field.index(after: separator)...]))
        })
    }
}

struct OSCView: View {
    @EnvironmentObject var model: AppModel
    @State private var search = ""
    private var filtered: [OSCEvent] {
        search.isEmpty ? model.oscEvents : model.oscEvents.filter { $0.address.localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        VStack(spacing: 0) {
            Table(filtered) {
                TableColumn("Address", value: \.address).width(min: 190, ideal: 260)
                TableColumn("Type", value: \.type).width(70)
                TableColumn("Value", value: \.value).width(min: 100, ideal: 180)
                TableColumn("Destination", value: \.destination).width(min: 140, ideal: 210)
                TableColumn("Updated") { event in Text(event.updatedAt, style: .time) }.width(80)
                TableColumn("Sent") { event in Text("\(event.count)").monospacedDigit() }.width(65)
            }
            HStack {
                Text("One row per OSC address, updated live").foregroundStyle(.secondary)
                Spacer()
                Button("Clear", action: model.clearOSC)
            }.padding(12)
        }
        .navigationTitle("OSC Messages")
        .searchable(text: $search, prompt: "Filter addresses")
    }
}

struct LogView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(model.logs.enumerated()), id: \.offset) { index, line in
                            Text(line).font(.system(.caption, design: .monospaced)).textSelection(.enabled).id(index)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).padding()
                }
                .onChange(of: model.logs.count) { _ in
                    if let last = model.logs.indices.last { proxy.scrollTo(last, anchor: .bottom) }
                }
            }
            Divider()
            HStack { Text("\(model.logs.count) lines").foregroundStyle(.secondary); Spacer(); Button("Clear", action: model.clearLogs) }.padding(12)
        }
        .navigationTitle("Logs")
    }
}

struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @State private var selectedSection = ""

    private var sections: [String] { Array(Set(model.configEntries.map(\.section))).sorted() }
    private var entries: [ConfigEntry] {
        selectedSection.isEmpty ? model.configEntries : model.configEntries.filter { $0.section == selectedSection }
    }

    var body: some View {
        VStack(spacing: 0) {
            if let error = model.configError {
                Text(error).foregroundStyle(.red).padding()
            }
            HStack(spacing: 0) {
                List(sections, id: \.self, selection: $selectedSection) { section in Text(section).tag(section) }
                    .frame(width: 190)
                Divider()
                Form {
                    ForEach(entries) { entry in
                        LabeledContent(label(for: entry.key)) {
                            editor(for: entry)
                        }
                    }
                }
                .formStyle(.grouped)
            }
            Divider()
            HStack {
                Text(model.isRunning ? "Restart the engine to apply changes." : "Changes will be applied the next time the engine starts.")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Reload", action: model.loadConfig)
                Button("Save", action: model.saveConfig).buttonStyle(.borderedProminent)
            }.padding(12)
        }
        .navigationTitle("Settings")
        .onAppear { if selectedSection.isEmpty { selectedSection = sections.first ?? "" } }
    }

    @ViewBuilder private func editor(for entry: ConfigEntry) -> some View {
        if entry.value == "true" || entry.value == "false" {
            Toggle("", isOn: model.boolBinding(for: entry.id)).labelsHidden()
        } else if entry.key == "osc.phrase_output_format" {
            Picker("", selection: model.binding(for: entry.id)) {
                Text("String").tag("string"); Text("Integer").tag("int"); Text("Float").tag("float")
            }.labelsHidden().frame(width: 160)
        } else {
            TextField("Value", text: model.binding(for: entry.id)).frame(minWidth: 240)
        }
    }

    private func label(for key: String) -> String {
        let names = [
            "app.licensekey": "License key", "app.auto_update": "Automatic updates", "app.debug": "Debug logs",
            "keeper.rekordbox_version": "Rekordbox version", "keeper.update_rate": "Master update rate (Hz)", "keeper.delay_compensation": "Delay compensation (ms)",
            "keeper.keep_warm": "Keep decks active", "keeper.non_master_update_every_nth": "Non-Master update divisor", "keeper.decks": "Number of decks", "osc.enabled": "Enable OSC",
            "osc.source": "Source address", "osc.destination": "Destinations", "osc.send_every_nth": "Send interval", "osc.phrase_output_format": "Phrase format"
        ]
        return names[key] ?? key
    }
}

@main
struct RkbxLinkMacApp: App {
    @StateObject private var model = AppModel()
    var body: some Scene {
        WindowGroup { ContentView().environmentObject(model) }
            .commands {
                CommandGroup(after: .appInfo) {
                    Button("Start") { model.start() }.disabled(model.isRunning)
                    Button("Stop") { model.stop() }.disabled(!model.isRunning)
                }
            }
        Settings { SettingsView().environmentObject(model).frame(width: 760, height: 520) }
    }
}
