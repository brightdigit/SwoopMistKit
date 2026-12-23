//
//  SimulatorRuntimeRecord+CloudKit.swift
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
public import MistKit
public import SwoopKit

// MARK: - SDK builds field

extension SimulatorRuntimeRecord {
  /// The CloudKit field that holds `sdkBuildNumbers` as a native `LIST<STRING>`.
  public static let sdkBuildNumbersFieldName = "sdkBuildNumbers"
}

// MARK: - CloudKitRecord Conformance

extension SimulatorRuntimeRecord: @retroactive CloudKitRecord {
  public static var cloudKitRecordType: String { "SimulatorRuntime" }

  public static func from(recordInfo: RecordInfo) -> Self? {
    guard let platformString = recordInfo.fields["platform"]?.stringValue,
      let platform = Platform(rawValue: platformString),
      let version = recordInfo.fields["version"]?.stringValue,
      let buildNumber = recordInfo.fields["buildNumber"]?.stringValue,
      let labelText = recordInfo.fields["releaseLabel"]?.stringValue,
      let releaseLabel = ReleaseLabel(labelText)
    else {
      return nil
    }

    let sdkBuildNumbers = Self.sdkBuildNumbers(in: recordInfo)

    return SimulatorRuntimeRecord(
      platform: platform,
      version: version,
      buildNumber: buildNumber,
      releaseLabel: releaseLabel,
      sdkBuildNumbers: sdkBuildNumbers
    )
  }

  public static func formatForDisplay(_ recordInfo: RecordInfo) -> String {
    let platform = recordInfo.fields["platform"]?.stringValue ?? "Unknown"
    let version = recordInfo.fields["version"]?.stringValue ?? "Unknown"
    let build = recordInfo.fields["buildNumber"]?.stringValue ?? "Unknown"
    let label = recordInfo.fields["releaseLabel"]?.stringValue ?? "Unknown"
    let sdkBuilds = Self.sdkBuildNumbers(in: recordInfo)

    var output = "\n  \(platform) \(version) \(label) (Build \(build))\n"
    output += "    SDKs: \(sdkBuilds.isEmpty ? "none" : sdkBuilds.joined(separator: ", "))"
    return output
  }

  public func toCloudKitFields() -> [String: FieldValue] {
    var fields: [String: FieldValue] = [
      "platform": .string(.value(platform.rawValue)),
      "version": .string(.value(version)),
      "buildNumber": .string(.value(buildNumber)),
      "isPrerelease": FieldValue(booleanValue: isPrerelease),
      "releaseLabel": .string(.value(releaseLabel.description)),
    ]

    // An empty list is left out rather than written, as before: `FieldValue.list(of:)`
    // returns `nil` for no elements, and an absent field reads back as `[]`.
    if let list = FieldValue.list(of: sdkBuildNumbers.map { .string(.value($0)) }) {
      fields[Self.sdkBuildNumbersFieldName] = list
    }

    return fields
  }
}

extension SimulatorRuntimeRecord {
  /// The SDK builds in a record's `sdkBuildNumbers` `STRING_LIST` field; a missing
  /// field or one of another kind is `[]`.
  fileprivate static func sdkBuildNumbers(in recordInfo: RecordInfo) -> [String] {
    recordInfo.fields[sdkBuildNumbersFieldName]?.listElements?.compactMap(\.stringValue) ?? []
  }
}
