import Foundation

/// How the installed root follows the latest source state.
enum CarPlayRootUpdate: Equatable {
  case keep
  case select(CarPlayScope)
  case install
  /// Replacing the root would close the page the driver has open above it.
  case wait
}

/// Main-thread owner of independent page requests; active replies are delivered on the main queue.
final class CarPlayBrowseController {
  private let client: CarPlayClient
  private var pendingRequests: Set<UUID> = []
  private(set) var sourceState = CarPlaySourceState.empty
  /// The state the installed root shows, which trails `sourceState` while a page covers the root.
  private(set) var presentedState: CarPlaySourceState?

  init(client: CarPlayClient) {
    self.client = client
  }

  var isLoading: Bool {
    return !pendingRequests.isEmpty
  }

  /// Invalidates presentation callbacks; an already-sent Flutter request still completes.
  func disconnect() {
    pendingRequests.removeAll()
    sourceState = .empty
    presentedState = nil
  }

  func updateSourceState(_ state: CarPlaySourceState, force: Bool) -> Bool {
    if !force && sourceState == state {
      return false
    }

    sourceState = state

    return true
  }

  func rootUpdate(isPageOpen: Bool) -> CarPlayRootUpdate {
    guard let presentedState else {
      return .install
    }

    if presentedState == sourceState {
      return .keep
    }

    if presentedState.serverAvailable == sourceState.serverAvailable,
      presentedState.localAvailable == sourceState.localAvailable
    {
      return .select(sourceState.preferredScope)
    }

    return isPageOpen ? .wait : .install
  }

  func didPresentSourceState() {
    presentedState = sourceState
  }

  func requestState(completion: @escaping (CarPlaySourceState) -> Void) {
    request(using: client.requestState, completion: completion)
  }

  func load(_ request: CarPlayListRequest, completion: @escaping (CarPlayListResult) -> Void) {
    self.request(using: { reply in client.requestList(request, completion: reply) }, completion: completion)
  }

  func perform(_ command: CarPlayCommand) {
    client.send(command)
  }

  private func request<Value>(
    using operation: (@escaping (Value) -> Void) -> Void,
    completion: @escaping (Value) -> Void
  ) {
    let requestID = UUID()
    pendingRequests.insert(requestID)

    operation { [weak self] result in
      DispatchQueue.main.async { [weak self] in
        guard let self, self.pendingRequests.remove(requestID) != nil else {
          return
        }

        completion(result)
      }
    }
  }
}
