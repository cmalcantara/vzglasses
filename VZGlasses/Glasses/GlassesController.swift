import Foundation
import Combine
import CoreBluetooth

#if canImport(UltraliteSDK)
import UltraliteSDK
#endif

/// Owns the connection lifecycle to the Vuzix Z100 and exposes observable
/// state to the UI. Routes all canvas writes through a `Compositor`.
public final class GlassesController: ObservableObject {

    // MARK: Connection state (UI-bound)
    @Published public var isReady: Bool = false
    @Published public var isScanning: Bool = false
    @Published public var isConnected: Bool = false
    @Published public var connectedDeviceName: String = ""
    @Published public var batteryLevel: Int = 0
    @Published public var isCharging: Bool = false
    @Published public var firmwareVersion: String = ""
    @Published public var brightness: Int = 15
    @Published public var statusBarHidden: Bool = false
    @Published public var hasControl: Bool = false
    @Published public var lastError: String? = nil
    @Published public var scannedPeripherals: [DiscoveredDevice] = []

    public struct DiscoveredDevice: Identifiable, Hashable {
        public let id: UUID
        public let name: String
        #if canImport(UltraliteSDK)
        public let peripheral: CBPeripheral
        #endif
    }

    public let compositor: Compositor
    public let logger: Logger
    public let batteryMonitor: BatteryMonitor?

    #if canImport(UltraliteSDK)
    private var bondedListeners: [Any] = []
    private var device: Ultralite? { UltraliteManager.shared.currentDevice }
    private let liveBackend = LiveCanvasBackend()
    #endif

    public init(logger: Logger = .shared, batteryMonitor: BatteryMonitor? = nil) {
        self.logger = logger
        self.batteryMonitor = batteryMonitor
        #if canImport(UltraliteSDK)
        self.compositor = Compositor(backend: liveBackend, logger: logger)
        #else
        self.compositor = Compositor(backend: NoopCanvasBackend(), logger: logger)
        #endif
        bind()
    }

    // MARK: Lifecycle

    public func startUp() {
        #if canImport(UltraliteSDK)
        if UltraliteManager.shared.isReady.value {
            isReady = true
            attachDeviceListeners()
            if let d = device {
                liveBackend.device = d
                isConnected = d.isConnected.value
                connectedDeviceName = d.getName()
                batteryLevel = d.batteryLevel.value
                if isConnected { onConnected() }
            } else {
                startScan()
            }
        } else {
            let l = BondListener<Bool>(listener: { [weak self] ready in
                DispatchQueue.main.async {
                    self?.isReady = ready
                    if ready { self?.startScan() }
                }
            })
            bondedListeners.append(l)
            UltraliteManager.shared.isReady.bind(listener: l)
        }
        observeNotifications()
        #else
        logger.warn("Glasses", "UltraliteSDK not linked — running in stub mode")
        #endif
    }

    private func bind() {}

    // MARK: Scanning

    public func startScan() {
        #if canImport(UltraliteSDK)
        guard !UltraliteManager.shared.isScanning.value else { return }
        scannedPeripherals = []
        isScanning = true
        logger.info("Glasses", "Starting BLE scan")
        _ = UltraliteManager.shared.startScan { [weak self] peripheral in
            DispatchQueue.main.async {
                guard let self = self else { return }
                let id = peripheral.identifier
                if self.scannedPeripherals.contains(where: { $0.id == id }) { return }
                let d = DiscoveredDevice(
                    id: id,
                    name: peripheral.name ?? "Unknown",
                    peripheral: peripheral
                )
                self.scannedPeripherals.append(d)
                self.logger.info("Glasses", "Discovered \(d.name)")
            }
        }
        #endif
    }

    public func stopScan() {
        #if canImport(UltraliteSDK)
        UltraliteManager.shared.stopScan()
        isScanning = false
        #endif
    }

    public func connect(to discovered: DiscoveredDevice) {
        #if canImport(UltraliteSDK)
        logger.info("Glasses", "Linking to \(discovered.name)")
        UltraliteManager.shared.link(device: discovered.peripheral) { [weak self] device in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if let d = device {
                    self.liveBackend.device = d
                    self.isConnected = d.isConnected.value
                    let name = d.getName()
                    self.connectedDeviceName = name.isEmpty ? discovered.name : name
                    self.attachDeviceListeners()
                    self.logger.info("Glasses", "Linked: \(self.connectedDeviceName)")
                    if self.isConnected { self.onConnected() }
                } else {
                    self.lastError = "Link failed"
                    self.logger.error("Glasses", "Link failed for \(discovered.name)")
                }
            }
        }
        #endif
    }

    public func disconnect() {
        #if canImport(UltraliteSDK)
        releaseControl()
        UltraliteManager.shared.unlink()
        liveBackend.device = nil
        isConnected = false
        hasControl = false
        connectedDeviceName = ""
        compositor.enabled = false
        logger.info("Glasses", "Unlinked")
        #endif
    }

    // MARK: Listeners

    #if canImport(UltraliteSDK)
    private func attachDeviceListeners() {
        guard let d = device else { return }

        let connListener = BondListener<Bool>(listener: { [weak self] connected in
            DispatchQueue.main.async {
                self?.isConnected = connected
                self?.logger.info("Glasses", connected ? "Connected" : "Disconnected")
                if connected {
                    self?.onConnected()
                } else {
                    self?.hasControl = false
                    self?.compositor.enabled = false
                }
            }
        })
        d.isConnected.bind(listener: connListener)
        bondedListeners.append(connListener)

        let battListener = BondListener<Int>(listener: { [weak self] level in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.batteryLevel = level
                let name = self.connectedDeviceName
                if !name.isEmpty {
                    self.batteryMonitor?.record(
                        deviceID: name,
                        level: level,
                        charging: self.isCharging
                    )
                }
            }
        })
        d.batteryLevel.bind(listener: battListener)
        bondedListeners.append(battListener)
    }

    private func observeNotifications() {
        let nc = NotificationCenter.default
        nc.addObserver(forName: NSNotification.Name.tap, object: nil, queue: .main) { [weak self] _ in
            self?.logger.info("Event", "tap")
        }
        nc.addObserver(forName: NSNotification.Name.power_button, object: nil, queue: .main) { [weak self] _ in
            self?.logger.info("Event", "power button")
        }
        nc.addObserver(forName: NSNotification.Name.display_state, object: nil, queue: .main) { [weak self] note in
            self?.logger.info("Event", "display_state \(String(describing: note.userInfo))")
        }
        nc.addObserver(forName: NSNotification.Name.displayTimeout, object: nil, queue: .main) { [weak self] _ in
            self?.logger.info("Event", "display timeout")
            self?.hasControl = false
        }
    }
    #endif

    private func onConnected() {
        #if canImport(UltraliteSDK)
        self.firmwareVersion = device?.getStringProperty(.version) ?? ""
        if let b = device?.getIntProperty(.brightness) {
            self.brightness = Int(b)
        }
        liveBackend.device = device
        requestControl()
        compositor.enabled = true
        compositor.rerender()
        #endif
    }

    // MARK: Control + properties

    public func requestControl() {
        #if canImport(UltraliteSDK)
        guard let d = device else { return }
        let ok = d.requestControl(
            layout: .canvas,
            timeout: 0,                  // 0 == keep on forever
            hideStatusBar: statusBarHidden,
            showTapAnimation: false,
            maxNumTaps: 1,
            autoReleaseControlOnDisplayTimeout: false
        )
        hasControl = ok
        logger.info("Glasses", "requestControl \(ok ? "ok" : "FAILED") (statusBarHidden=\(statusBarHidden))")
        #endif
    }

    public func releaseControl() {
        #if canImport(UltraliteSDK)
        device?.releaseControl()
        hasControl = false
        logger.info("Glasses", "releaseControl")
        #endif
    }

    public func setStatusBarHidden(_ hidden: Bool) {
        statusBarHidden = hidden
        #if canImport(UltraliteSDK)
        device?.setLayout(layout: .canvas, timeout: 0, hideStatusBar: hidden)
        logger.info("Glasses", "statusBarHidden -> \(hidden)")
        compositor.rerender()
        #endif
    }

    public func setBrightness(_ value: Int) {
        let clamped = max(0, min(50, value))
        brightness = clamped
        #if canImport(UltraliteSDK)
        device?.setIntProperty(.brightness, value: Int64(clamped))
        logger.info("Glasses", "brightness -> \(clamped)")
        #endif
    }
}
