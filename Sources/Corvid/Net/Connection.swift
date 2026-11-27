import Foundation
import Network

/// Byte transport used by the mail clients. `NWConnectionShim` is the only
/// production implementation; the protocol keeps the IMAP/SMTP protocol code
/// testable without a network socket.
protocol MailTransport: AnyObject {
    func start() async throws
    func send(_ data: Data) async throws
    func receive() async throws -> Data
    func cancel()
}

private final class TimeoutGate: @unchecked Sendable {
    private let lock = NSLock()
    private var claimed = false

    func claim() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !claimed else { return false }
        claimed = true
        return true
    }
}

/// Bounds operations whose NWConnection callbacks can otherwise remain pending
/// forever when a server accepts a socket but never completes TLS or a reply.
private func withTimeout<T>(
    seconds: TimeInterval,
    operation: @escaping () async throws -> T,
    onTimeout: @escaping () -> Void
) async throws -> T {
    let gate = TimeoutGate()
    return try await withCheckedThrowingContinuation { continuation in
        let timer = DispatchWorkItem {
            if gate.claim() {
                onTimeout()
                continuation.resume(throwing: MailError.network("Timed out waiting for the mail server."))
            }
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + seconds, execute: timer)

        Task {
            do {
                let value = try await operation()
                if gate.claim() {
                    timer.cancel()
                    continuation.resume(returning: value)
                }
            } catch {
                if gate.claim() {
                    timer.cancel()
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}

/// A small async wrapper around NWConnection with TLS, shared by IMAP and SMTP.
final class NWConnectionShim: MailTransport {
    private let connection: NWConnection
    private var readyContinuation: CheckedContinuation<Void, Error>?
    private var started = false

    init(host: String, port: UInt16, queue: DispatchQueue) throws {
        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            throw MailError.network("Invalid port \(port)")
        }
        let tls = NWProtocolTLS.Options()
        let tcp = NWProtocolTCP.Options()
        tcp.connectionTimeout = 20
        tcp.noDelay = true
        let parameters = NWParameters(tls: tls, tcp: tcp)
        parameters.allowLocalEndpointReuse = true
        connection = NWConnection(host: NWEndpoint.Host(host), port: nwPort, using: parameters)
        self.queue = queue
    }

    private let queue: DispatchQueue

    func start() async throws {
        guard !started else { return }
        started = true
        do {
            try await withTimeout(seconds: 15, operation: {
                try await self.startConnection()
            }, onTimeout: {
                self.connection.cancel()
            })
        } catch {
            started = false
            throw error
        }
    }

    private func startConnection() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            readyContinuation = continuation
            connection.stateUpdateHandler = { [weak self] state in
                guard let self else { return }
                switch state {
                case .ready:
                    self.resumeReady(.success(()))
                case .failed(let error):
                    self.resumeReady(.failure(MailError.network(error.localizedDescription)))
                case .cancelled:
                    self.resumeReady(.failure(MailError.network("Connection cancelled")))
                case .waiting(let error):
                    if case .dns = error {
                        self.resumeReady(.failure(MailError.network(error.localizedDescription)))
                    }
                default:
                    break
                }
            }
            connection.start(queue: queue)
        }
    }

    private func resumeReady(_ result: Result<Void, Error>) {
        guard let continuation = readyContinuation else { return }
        readyContinuation = nil
        continuation.resume(with: result)
    }

    func send(_ data: Data) async throws {
        try await withTimeout(seconds: 15, operation: {
            try await self.sendUnbounded(data)
        }, onTimeout: {
            self.connection.cancel()
        })
    }

    private func sendUnbounded(_ data: Data) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            connection.send(content: data, completion: .contentProcessed { error in
                if let error {
                    continuation.resume(throwing: MailError.network(error.localizedDescription))
                } else {
                    continuation.resume()
                }
            })
        }
    }

    func receive() async throws -> Data {
        try await withTimeout(seconds: 15, operation: {
            try await self.receiveUnbounded()
        }, onTimeout: {
            self.connection.cancel()
        })
    }

    private func receiveUnbounded() async throws -> Data {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Data, Error>) in
            connection.receive(minimumIncompleteLength: 1, maximumLength: 512 * 1024) { data, _, isComplete, error in
                if let error {
                    continuation.resume(throwing: MailError.network(error.localizedDescription))
                    return
                }
                if let data, !data.isEmpty {
                    continuation.resume(returning: data)
                    return
                }
                if isComplete {
                    continuation.resume(returning: Data())
                    return
                }
                continuation.resume(returning: Data())
            }
        }
    }

    func cancel() {
        connection.stateUpdateHandler = nil
        connection.cancel()
    }
}
