//
//  CLIRunner.swift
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

internal import Foundation
internal import SwoopMistKit

/// Runs a `swoopmist` invocation and returns its exit code.
///
/// Kept apart from `@main` so tests can call it directly. Errors never escape:
/// a thrown error becomes a message on standard error and exit code 1, instead
/// of the trap (exit 133) an error escaping `main` would cause.
public enum CLIRunner {
  /// Runs `swoopmist` with the arguments after the executable name.
  /// - Parameters:
  ///   - args: The command-line arguments, without the executable name.
  ///   - output: Where usage text goes. Defaults to standard output.
  ///   - errorOutput: Where error messages go. Defaults to standard error.
  /// - Returns: `0` on success, `1` otherwise.
  public static func run(
    _ args: [String],
    output: @Sendable (String) -> Void = standardOutput,
    errorOutput: @Sendable (String) -> Void = standardError
  ) async -> Int32 {
    let command = args.first ?? "sync"

    if ["--help", "-h", "help"].contains(command) {
      return printHelp(for: args.dropFirst().first, output: output, errorOutput: errorOutput)
    }

    // `<command> --help`: answered here so `output` sees it. Each command also
    // checks for help itself, before loading configuration.
    if let help = CommandHelp.named(command), CommandHelp.isHelpRequested(args.dropFirst()) {
      output(help.text)
      return 0
    }

    do {
      guard try await dispatch(command, args) else {
        errorOutput("Error: Unknown command '\(command)'\n")
        errorOutput(CommandHelp.overview)
        return 1
      }
      return 0
    } catch let error as ConfigurationError {
      errorOutput("Error: \(error.message)")
      return 1
    } catch {
      errorOutput("Error: \(error)")
      return 1
    }
  }

  /// Runs the named command. Returns `false` if there is no such command.
  private static func dispatch(_ command: String, _ args: [String]) async throws -> Bool {
    switch command {
    case "sync":
      try await SyncCommand.run(args)
    case "status":
      try await StatusCommand.run(args)
    case "list":
      try await ListCommand.run(args)
    case "export":
      try await ExportCommand.run(args)
    case "clear":
      try await ClearCommand.run(args)
    case "delete-runtimes":
      try await DeleteRuntimesCommand.run(args)
    default:
      return false
    }
    return true
  }

  /// Prints to standard output.
  @Sendable
  public static func standardOutput(_ message: String) {
    print(message)
  }

  /// Prints to standard error.
  @Sendable
  public static func standardError(_ message: String) {
    FileHandle.standardError.write(Data((message + "\n").utf8))
  }

  private static func printHelp(
    for name: String?,
    output: @Sendable (String) -> Void,
    errorOutput: @Sendable (String) -> Void
  ) -> Int32 {
    guard let name else {
      output(CommandHelp.overview)
      return 0
    }
    guard let help = CommandHelp.named(name) else {
      errorOutput("Error: Unknown command '\(name)'\n")
      errorOutput(CommandHelp.overview)
      return 1
    }
    output(help.text)
    return 0
  }
}
