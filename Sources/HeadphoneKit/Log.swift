import os

/// Messages for Console.app, under the subsystem "io.github.ultrabar".
enum Log {
    static let transport = Logger(subsystem: "io.github.ultrabar", category: "transport")
    static let discovery = Logger(subsystem: "io.github.ultrabar", category: "discovery")
}
