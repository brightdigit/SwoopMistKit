//
//  CommandHelp.swift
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

public import ConfigKeyKit
internal import Foundation

/// One flag in a command's `--help` output.
public struct HelpFlag: Sendable, Equatable {
  /// The flag as typed, with its leading `--`.
  public let flag: String
  /// The environment variable that sets the same value, if any.
  public let environmentVariable: String?
  /// `true` when the flag takes a value (`--output <value>`).
  public let takesValue: Bool
  /// What the flag does.
  public let summary: String

  /// Builds a flag from its configuration key, so the name and environment
  /// variable can't drift from what ``ConfigurationLoader`` reads.
  internal init(
    _ key: some ConfigurationKey,
    takesValue: Bool,
    _ summary: String
  ) {
    self.flag = "--" + (key.key(for: .commandLine) ?? "")
    self.environmentVariable = key.key(for: .environment)
    self.takesValue = takesValue
    self.summary = summary
  }

  internal static func switchFlag(_ key: some ConfigurationKey, _ summary: String) -> Self {
    Self(key, takesValue: false, summary)
  }

  internal static func option(_ key: some ConfigurationKey, _ summary: String) -> Self {
    Self(key, takesValue: true, summary)
  }
}

/// The `--help` text for one `swoopmist` command.
public struct CommandHelp: Sendable, Equatable {
  /// The command name (`export`).
  public let name: String
  /// A one-line description.
  public let summary: String
  /// The command's own flags, then the shared CloudKit flags.
  public let flags: [HelpFlag]

  /// The arguments that ask for help.
  public static let helpFlags: Set<String> = ["--help", "-h"]

  /// Whether the arguments after the command name ask for help.
  public static func isHelpRequested(_ args: some Sequence<String>) -> Bool {
    args.contains { helpFlags.contains($0) }
  }

  /// Prints `help` and returns `true` when the arguments (after the command
  /// name) ask for help. Call it before loading configuration.
  @discardableResult
  public static func printIfRequested(_ args: [String], for help: CommandHelp) -> Bool {
    guard isHelpRequested(args.dropFirst()) else {
      return false
    }
    print(help.text)
    return true
  }

  /// The usage text for this command.
  public var text: String {
    var lines = ["Usage: swoopmist \(name) [options]", "", summary, "", "Options:"]
    for flag in flags {
      let label = flag.takesValue ? "\(flag.flag) <value>" : flag.flag
      var line = "  \(label)".padding(toLength: 38, withPad: " ", startingAt: 0)
      line += " " + flag.summary
      if let env = flag.environmentVariable {
        line += " [env: \(env)]"
      }
      lines.append(line)
    }
    lines.append(
      "  -h, --help".padding(toLength: 38, withPad: " ", startingAt: 0) + " Show this help")
    return lines.joined(separator: "\n")
  }

  private static let connection: [HelpFlag] = [
    .option(
      ConfigurationKeys.CloudKit.containerID,
      "CloudKit container identifier"
    ),
    .option(ConfigurationKeys.CloudKit.keyID, "CloudKit server-to-server key ID"),
    .option(ConfigurationKeys.CloudKit.privateKeyPath, "Path to the private key (.pem)"),
    .option(ConfigurationKeys.CloudKit.privateKey, "Private key PEM contents"),
    .option(ConfigurationKeys.CloudKit.environment, "development or production"),
  ]

  /// `swoopmist sync`.
  public static let sync = CommandHelp(
    name: "sync",
    summary: "Sync data to CloudKit (the default command).",
    flags: [
      .switchFlag(ConfigurationKeys.Sync.dryRun, "Fetch and report without writing"),
      .switchFlag(ConfigurationKeys.Sync.restoreImagesOnly, "Sync restore images only"),
      .switchFlag(ConfigurationKeys.Sync.xcodeOnly, "Sync Xcode versions only"),
      .switchFlag(ConfigurationKeys.Sync.swiftOnly, "Sync Swift versions only"),
      .switchFlag(ConfigurationKeys.Sync.runtimesOnly, "Sync simulator runtimes only"),
      .switchFlag(ConfigurationKeys.Sync.noBetas, "Skip prerelease versions"),
      .switchFlag(ConfigurationKeys.Sync.noAppleWiki, "Skip TheAppleWiki"),
      .switchFlag(ConfigurationKeys.Sync.verbose, "Verbose output"),
      .switchFlag(ConfigurationKeys.Sync.force, "Ignore fetch throttling"),
      .option(ConfigurationKeys.Sync.minInterval, "Minimum seconds between fetches"),
      .option(ConfigurationKeys.Sync.source, "Fetch a single data source"),
      .option(ConfigurationKeys.Sync.jsonOutputFile, "Write the sync result as JSON"),
      .option(ConfigurationKeys.VirtualBuddy.apiKey, "VirtualBuddy TSS API key"),
      .option(
        ConfigurationKeys.Fetch.intervalGlobal, "Minimum seconds between fetches, all sources"),
    ] + connection
  )

  /// `swoopmist status`.
  public static let status = CommandHelp(
    name: "status",
    summary: "Show CloudKit data source status.",
    flags: [
      .switchFlag(ConfigurationKeys.Status.errorsOnly, "Only sources with errors"),
      .switchFlag(ConfigurationKeys.Status.detailed, "Show fetch durations and intervals"),
    ] + connection
  )

  /// `swoopmist list`.
  public static let list = CommandHelp(
    name: "list",
    summary: "List CloudKit records.",
    flags: [
      .switchFlag(ConfigurationKeys.List.restoreImages, "List restore images"),
      .switchFlag(ConfigurationKeys.List.xcodeVersions, "List Xcode versions"),
      .switchFlag(ConfigurationKeys.List.swiftVersions, "List Swift versions"),
    ] + connection
  )

  /// `swoopmist export`.
  public static let export = CommandHelp(
    name: "export",
    summary: "Export CloudKit data to JSON.",
    flags: [
      .option(ConfigurationKeys.Export.output, "Write to a file instead of stdout"),
      .switchFlag(ConfigurationKeys.Export.pretty, "Pretty-print the JSON"),
      .switchFlag(ConfigurationKeys.Export.signedOnly, "Only signed restore images"),
      .switchFlag(ConfigurationKeys.Export.noBetas, "Skip prerelease versions"),
      .switchFlag(ConfigurationKeys.Export.verbose, "Verbose output"),
      .option(ConfigurationKeys.Export.snapshot, "Write a release-data snapshot to this path"),
      .switchFlag(ConfigurationKeys.Export.allowProduction, "Let --snapshot read Production"),
    ] + connection
  )

  /// `swoopmist clear`.
  public static let clear = CommandHelp(
    name: "clear",
    summary: "Clear all CloudKit records.",
    flags: [
      .switchFlag(ConfigurationKeys.Clear.yes, "Skip the confirmation prompt"),
      .switchFlag(ConfigurationKeys.Clear.verbose, "Verbose output"),
    ] + connection
  )

  /// `swoopmist delete-runtimes`.
  public static let deleteRuntimes = CommandHelp(
    name: "delete-runtimes",
    summary: "Delete only SimulatorRuntime records (a dry run unless --confirm-delete).",
    flags: [
      HelpFlag(
        OptionalConfigKey<Bool>(cli: "confirm-delete"),
        takesValue: false,
        "Actually delete (development only)"
      )
    ] + connection
  )

  /// Every command, in the order `swoopmist --help` lists them.
  public static let all: [CommandHelp] = [sync, status, list, export, clear, deleteRuntimes]

  /// The help for a command name, or `nil` if there is no such command.
  public static func named(_ name: String) -> CommandHelp? {
    all.first { $0.name == name }
  }

  /// The top-level usage text, listing every command.
  public static var overview: String {
    var lines = ["Usage: swoopmist <command> [options]", "", "Commands:"]
    for command in all {
      lines.append(
        "  " + command.name.padding(toLength: 16, withPad: " ", startingAt: 0) + command.summary)
    }
    lines.append(
      "  " + "help".padding(toLength: 16, withPad: " ", startingAt: 0)
        + "Show help; 'help <command>' for one command")
    lines += ["", "Run 'swoopmist <command> --help' for a command's options."]
    return lines.joined(separator: "\n")
  }
}
