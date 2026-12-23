//
//  CLIRunnerTests.swift
//  SwoopMistKit
//
//  Created by Leo Dion.
//  Copyright © 2026 BrightDigit.
//
//  Permission is hereby granted, free of charge, to any person
//  obtaining a copy of this software and associated documentation
//  files (the "Software"), to deal in the Software without
//  restriction, including without limitation the rights to use,
//  copy, modify, merge, publish, distribute, sublicense, and/or
//  sell copies of the Software, and to permit persons to whom the
//  Software is furnished to do so, subject to the following
//  conditions:
//
//  The above copyright notice and this permission notice shall be
//  included in all copies or substantial portions of the Software.
//
//  THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
//  EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES
//  OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
//  NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT
//  HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY,
//  WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
//  FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR
//  OTHER DEALINGS IN THE SOFTWARE.
//

import Foundation
import Synchronization
import Testing

@testable import SwoopMistKit
@testable import SwoopMistKitCLICore

/// Collects what the runner prints.
private final class Capture: Sendable {
  private let lines = Mutex<[String]>([])

  func append(_ line: String) {
    lines.withLock { $0.append(line) }
  }

  var text: String {
    lines.withLock { $0.joined(separator: "\n") }
  }
}

/// Regression tests for #52. They run with no `CLOUDKIT_*` variables set, as
/// the issue's reproduction did, and the help paths must not need any.
@Suite("CLIRunner")
internal struct CLIRunnerTests {
  private static let commandNames = CommandHelp.all.map(\.name)

  private static func run(_ args: [String]) async -> (code: Int32, out: String, err: String) {
    let out = Capture()
    let err = Capture()
    let code = await CLIRunner.run(
      args,
      output: { out.append($0) },
      errorOutput: { err.append($0) }
    )
    return (code, out.text, err.text)
  }

  @Test("commands are the six documented ones")
  internal func commandList() {
    #expect(
      Self.commandNames == ["sync", "status", "list", "export", "clear", "delete-runtimes"]
    )
  }

  @Test("top-level help", arguments: [["--help"], ["-h"], ["help"]])
  internal func topLevelHelp(args: [String]) async {
    let result = await Self.run(args)
    #expect(result.code == 0)
    #expect(result.out.contains("Usage: swoopmist <command>"))
    #expect(!result.err.contains("Unknown command"))
    #expect(!result.out.contains("Unknown command"))
    for name in Self.commandNames {
      #expect(result.out.contains(name))
    }
  }

  @Test(
    "<command> --help and -h",
    arguments: ["sync", "status", "list", "export", "clear", "delete-runtimes"], ["--help", "-h"])
  internal func commandHelp(command: String, flag: String) async {
    let result = await Self.run([command, flag])
    #expect(result.code == 0)
    #expect(result.out.contains("Usage: swoopmist \(command)"))
    #expect(result.out.contains("--help"))
    #expect(result.err.isEmpty)
  }

  @Test(
    "help <command>", arguments: ["sync", "status", "list", "export", "clear", "delete-runtimes"])
  internal func helpSubcommand(command: String) async {
    let result = await Self.run(["help", command])
    #expect(result.code == 0)
    #expect(result.out.contains("Usage: swoopmist \(command)"))
  }

  @Test("export help lists its flags")
  internal func exportFlags() async {
    let result = await Self.run(["export", "--help"])
    for flag in ["--snapshot", "--allow-production", "--output", "--cloudkit-key-id"] {
      #expect(result.out.contains(flag))
    }
  }

  @Test("an unknown command exits non-zero with usage")
  internal func unknownCommand() async {
    let result = await Self.run(["bogus"])
    #expect(result.code != 0)
    #expect(result.err.contains("Unknown command 'bogus'"))
    #expect(result.err.contains("Usage: swoopmist"))
  }

  @Test("help for an unknown command exits non-zero")
  internal func helpUnknown() async {
    let result = await Self.run(["help", "bogus"])
    #expect(result.code != 0)
  }

  @Test("export with no credentials fails cleanly")
  internal func exportWithoutCredentials() async throws {
    try #require(ProcessInfo.processInfo.environment["CLOUDKIT_KEY_ID"] == nil)
    try #require(ProcessInfo.processInfo.environment["CLOUDKIT_PRIVATE_KEY"] == nil)
    try #require(ProcessInfo.processInfo.environment["CLOUDKIT_PRIVATE_KEY_PATH"] == nil)
    let result = await Self.run(["export"])
    #expect(result.code == 1)
    #expect(result.err.contains("CloudKit key ID required"))
  }
}
