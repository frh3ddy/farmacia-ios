import Foundation
import os

extension Logger {
    /// Console.app, subsystem com.farmacia.ios. Values are hidden in Release unless marked public.
    static let app = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.farmacia.ios", category: "app")

    /// The error's type and code are readable in Release; its text may name a product or a person, so it stays hidden.
    func failure(_ what: StaticString, _ error: Error) {
        let code = error as NSError
        self.error("\(String(describing: what), privacy: .public): \(code.domain, privacy: .public) \(code.code, privacy: .public) \(error)")
    }
}

// MARK: - App Configuration

enum AppConfiguration {
    
    // MARK: - Environment
    
    enum Environment {
        case development
        case staging
        case production
    }
    
    static var current: Environment {
        #if DEBUG
        return .development
        #else
        return .production
        #endif
    }
    
    // MARK: - API Configuration
    
    // The Mac's Bonjour name (System Settings → General → Sharing → Local hostname),
    // so a new DHCP address doesn't break device builds. ATS allows .local over HTTP
    // (NSAllowsLocalNetworking). Debug only: the published app doesn't carry it.
    #if DEBUG
    private static let localServerURL = "http://Fredys-Mac-mini.local:3000"
    #else
    private static let localServerURL = ""
    #endif
    
    static var apiBaseURL: String {
        switch current {
        case .development:
            return localServerURL
        case .staging:
            return "https://api-staging-f44c.up.railway.app"
        case .production:
            return "https://api-production-243c.up.railway.app"
        }
    }
    
    // MARK: - Session Configuration
    
    static let sessionRefreshThresholdSeconds: TimeInterval = 30 * 60 // 30 minutes before expiry
    
    // MARK: - Keychain Configuration
    
    static let keychainServiceName = "com.farmacia.ios"
    static let deviceTokenKey = "deviceToken"
    static let employeeIdKey = "employeeId"
    
    // MARK: - App Info
    
    static var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }
    
    static var buildNumber: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
    }
}
