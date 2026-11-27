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
