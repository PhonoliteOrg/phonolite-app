import Foundation
import Security

/// Native artwork uses the authenticated SPKI even while Dart is suspended.
/// Sessions have no CA fallback or automatic redirects.
final class PinnedArtworkSession: NSObject {
  static let maximumArtworkBytes = 16 * 1024 * 1024

  private let host: String
  private let port: Int
  private let pin: String
  private let transferLock = NSLock()
  private var transfers: [Int: ArtworkTransfer] = [:]

  private final class ArtworkTransfer {
    var data = Data()
    var accepted = false
    let completion: (Data?) -> Void

    init(completion: @escaping (Data?) -> Void) {
      self.completion = completion
    }
  }

  private init(host: String, port: Int, pin: String) {
    self.host = host.lowercased()
    self.port = port
    self.pin = pin
  }

  static func request(url: URL, token: String?) -> URLRequest {
    var request = URLRequest(url: url)
    request.timeoutInterval = 15
    if let token, !token.isEmpty {
      request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    }
    return request
  }

  static func make(url: URL, pin: String, configuration: URLSessionConfiguration? = nil) -> URLSession? {
    guard url.scheme == "https", let host = url.host, url.user == nil, url.password == nil,
          pin.count == 64, pin.allSatisfy({ "0123456789abcdef".contains($0) }) else {
      return nil
    }

    let settings = configuration ?? URLSessionConfiguration.ephemeral
    settings.tlsMinimumSupportedProtocolVersion = .TLSv13
    settings.timeoutIntervalForRequest = 15
    settings.timeoutIntervalForResource = 15

    return URLSession(
      configuration: settings,
      delegate: PinnedArtworkSession(host: host, port: url.port ?? 443, pin: pin),
      delegateQueue: nil
    )
  }

  /// Data-task completion handlers bypass URLSessionDataDelegate, so production artwork uses this bounded delegate task.
  static func artworkTask(
    in session: URLSession, request: URLRequest, completion: @escaping (Data?) -> Void
  ) -> URLSessionDataTask? {
    guard let owner = session.delegate as? PinnedArtworkSession else {
      return nil
    }

    let task = session.dataTask(with: request)
    owner.transferLock.lock()
    owner.transfers[task.taskIdentifier] = ArtworkTransfer(completion: completion)
    owner.transferLock.unlock()
    return task
  }

  static func fileArtwork(_ url: URL) -> Data? {
    guard let file = try? FileHandle(forReadingFrom: url) else {
      return nil
    }
    defer { try? file.close() }

    guard let data = try? file.read(upToCount: maximumArtworkBytes + 1),
          data.count <= maximumArtworkBytes else {
      return nil
    }
    return data
  }
}

extension PinnedArtworkSession: URLSessionDataDelegate {
  func urlSession(
    _ session: URLSession,
    dataTask: URLSessionDataTask,
    didReceive response: URLResponse,
    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
  ) {
    let httpResponse = response as? HTTPURLResponse
    let length = response.expectedContentLength
    let accepted = httpResponse.map { (200..<300).contains($0.statusCode) } == true &&
      (length < 0 || length <= Int64(Self.maximumArtworkBytes))

    transferLock.lock()
    transfers[dataTask.taskIdentifier]?.accepted = accepted
    transferLock.unlock()
    completionHandler(accepted ? .allow : .cancel)
  }

  func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
    transferLock.lock()
    let transfer = transfers[dataTask.taskIdentifier]
    let tooLarge: Bool
    if let transfer, transfer.accepted,
       data.count <= Self.maximumArtworkBytes - transfer.data.count {
      transfer.data.append(data)
      tooLarge = false
    } else {
      transfer?.accepted = false
      tooLarge = true
    }
    transferLock.unlock()

    if tooLarge {
      dataTask.cancel()
    }
  }

  func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
    transferLock.lock()
    let transfer = transfers.removeValue(forKey: task.taskIdentifier)
    transferLock.unlock()
    guard let transfer else {
      return
    }

    transfer.completion(error == nil && transfer.accepted && !transfer.data.isEmpty ? transfer.data : nil)
  }

  func urlSession(
    _ session: URLSession,
    task: URLSessionTask,
    didReceive challenge: URLAuthenticationChallenge,
    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
  ) {
    let space = challenge.protectionSpace

    guard space.authenticationMethod == NSURLAuthenticationMethodServerTrust,
          space.host.lowercased() == host, space.port == port,
          let trust = space.serverTrust,
          let certificate = SecTrustGetCertificateAtIndex(trust, 0) else {
      completionHandler(.cancelAuthenticationChallenge, nil)

      return
    }

    let der = SecCertificateCopyData(certificate) as Data

    // The Rust helper checks certificate validity and hashes the complete SPKI.
    let actual: String? = der.withUnsafeBytes { bytes in
      guard let value = phonolite_security_spki(
        bytes.bindMemory(to: UInt8.self).baseAddress, bytes.count
      ) else {
        return nil
      }

      defer { phonolite_quic_free_string(value) }

      return String(cString: value)
    }

    guard actual == pin else {
      completionHandler(.cancelAuthenticationChallenge, nil)

      return
    }

    completionHandler(.useCredential, URLCredential(trust: trust))
  }

  func urlSession(
    _ session: URLSession,
    task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) {
    completionHandler(nil)
  }
}
