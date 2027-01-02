import Foundation
import Testing
@testable import FarmaciaKit

struct NetworkErrorTests {
    @Test("given an API error body, should prefer message over error code",
          arguments: [
            (#"{"success":false,"error":"BAD","message":"PIN incorrecto"}"#, "PIN incorrecto"),
            (#"{"success":false,"error":"BAD"}"#, "BAD"),
            (#"{"success":false}"#, "Ocurrió un error desconocido"),
          ])
    func displayMessage(json: String, expected: String) throws {
        let body = try JSONDecoder().decode(APIErrorResponse.self, from: Data(json.utf8))
        #expect(body.displayMessage == expected)
    }

    @Test("given an HTTP error with a server message, should show that message")
    func httpErrorUsesMessage() {
        #expect(NetworkError.httpError(statusCode: 400, message: "Stock insuficiente").errorDescription == "Stock insuficiente")
    }

    @Test("given auth/connectivity errors, should be recoverable; decoding should not")
    func recoverability() {
        #expect(NetworkError.sessionExpired.isRecoverable)
        #expect(NetworkError.networkUnavailable.isRecoverable)
        #expect(!NetworkError.invalidURL.isRecoverable)
    }

    // MARK: A request that never got an answer

    @Test("given Wi-Fi on but no internet behind it, or the server out of reach, should count as offline: the write waits in the queue",
          arguments: [URLError.Code.notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .dnsLookupFailed,
                      .cannotConnectToHost, .dataNotAllowed, .internationalRoamingOff, .callIsActive])
    func offlineCodes(code: URLError.Code) {
        let error = NetworkError(URLError(code))
        #expect(error.isConnectivityFailure)
        #expect(OfflineReplay.afterFailure(error) == .stopAndKeep)
        guard case .networkUnavailable = error else { Issue.record("\(error)"); return }
    }

    @Test("given a timeout or a cancelled request, should keep its own case; a cancelled one isn't a connection failure")
    func timeoutAndCancelled() {
        guard case .timeout = NetworkError(URLError(.timedOut)) else { Issue.record("not a timeout"); return }
        #expect(NetworkError.timeout.isConnectivityFailure)
        #expect(NetworkError.isCancellation(NetworkError(URLError(.cancelled))))
        #expect(!NetworkError.cancelled.isConnectivityFailure)
    }

    @Test("given any other failure to connect, should not queue it")
    func otherCodes() {
        #expect(!NetworkError(URLError(.badServerResponse)).isConnectivityFailure)
        #expect(!NetworkError(URLError(.serverCertificateUntrusted)).isConnectivityFailure)
    }

    @Test("given a technical failure, should say what to do in Spanish, never the system's text")
    func plainTexts() {
        let technical = URLError(.badServerResponse, userInfo: [NSLocalizedDescriptionKey: "The operation couldn’t be completed."])
        for error in [NetworkError.decodingError(technical), .encodingError(technical), .unknown(technical)] {
            #expect(error.errorDescription?.contains("couldn’t") == false)
            #expect(error.errorDescription?.contains("ntenta de nuevo") == true)
        }
        #expect(NetworkError.unknown(NetworkError.timeout).errorDescription == NetworkError.timeout.errorDescription)
    }
}
