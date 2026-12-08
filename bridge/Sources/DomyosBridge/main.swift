#if canImport(CoreBluetooth)
    import CoreBluetooth
    import Dispatch
    import DomyosBridgeKit
    import Foundation

    setbuf(stdout, nil)

    final class AppController {
        private let peripheral: BridgePeripheral
        private let central: TreadmillCentral
        private var shuttingDown = false

        init(speed: Double, incline: Double, autoStart: Bool, allowControl: Bool) {
            peripheral = BridgePeripheral(allowControl: allowControl)
            central = TreadmillCentral(speed: speed, incline: incline, autoStart: autoStart)
            peripheral.onControl = { [weak central] opcode, payload in
                central?.handleControl(opcode, payload)
                return 0x01
            }
            central.onMetrics = { [weak peripheral] metrics in
                peripheral?.update(metrics)
            }
            central.onLog = { print("TREADMILL \($0)") }
            peripheral.log = { print("BRIDGE \($0)") }
        }

        func shutdown() {
            guard !shuttingDown else { return }
            shuttingDown = true
            print("SHUTDOWN: sending stop")
            central.stopBelt()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                self.central.disconnect()
                self.peripheral.stop()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                    exit(0)
                }
            }
        }
    }

    struct Options {
        var speed = 4.0
        var incline = 3.0
        var autoStart = false
        var allowControl = false
    }

    func usage() {
        print(
            """
            Usage: DomyosBridge [options]

              --speed <km/h>       target speed (default 4.0)
              --incline <percent>  target incline (default 3.0)
              --start              start the belt after init (explicit action)
              --allow-control      forward Zwift FTMS control requests to the treadmill
              --help               show this help

            The bridge connects to a Domyos-... console. Connecting runs the init
            sequence, which sets speed and incline to zero. Start the bridge before
            the workout, not in the middle of a run.
            """
        )
    }

    func parseOptions() -> Options {
        var options = Options()
        let args = CommandLine.arguments
        var index = 1

        func nextValue(_ name: String) -> String {
            index += 1
            guard index < args.count else {
                print("Missing value for \(name)")
                exit(2)
            }
            return args[index]
        }

        while index < args.count {
            switch args[index] {
            case "--speed":
                options.speed = Double(nextValue("--speed")) ?? options.speed
            case "--incline":
                options.incline = Double(nextValue("--incline")) ?? options.incline
            case "--start":
                options.autoStart = true
            case "--allow-control":
                options.allowControl = true
            case "--help", "-h":
                usage()
                exit(0)
            default:
                print("Unknown option: \(args[index])")
                usage()
                exit(2)
            }
            index += 1
        }
        return options
    }

    let options = parseOptions()
    print(
        String(
            format: "Starting bridge: speed=%.1f km/h incline=%.1f %% start=%@ control=%@",
            options.speed,
            options.incline,
            options.autoStart ? "yes" : "no",
            options.allowControl ? "yes" : "no"
        )
    )
    if options.autoStart {
        print("WARNING: the belt will start after init. Stay clear of the treadmill.")
    }

    let controller = AppController(
        speed: options.speed,
        incline: options.incline,
        autoStart: options.autoStart,
        allowControl: options.allowControl
    )

    var signalSources: [DispatchSourceSignal] = []
    for sig in [SIGINT, SIGTERM] {
        signal(sig, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
        source.setEventHandler {
            controller.shutdown()
        }
        source.resume()
        signalSources.append(source)
    }

    print("Bridge running. Ctrl-C or SIGTERM stops the belt and exits.")
    RunLoop.main.run()
#else
    print("DomyosBridge requires macOS and CoreBluetooth.")
#endif
