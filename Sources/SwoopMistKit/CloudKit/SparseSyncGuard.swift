//
//  SparseSyncGuard.swift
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

internal import SwoopKit

/// Validates fetched upstream datasets before ``SyncEngine`` writes or deletes CloudKit records.
///
/// Prevents a partial or empty upstream response from overwriting or deleting good records
/// in CloudKit (particularly Production).
public enum SparseSyncGuard: Sendable {
  /// Default minimum ratio of fetched records to existing CloudKit records (`0.5` = 50%).
  public static let defaultMinimumRetentionRatio: Double = 0.5

  /// Minimum existing record count required before applying the retention ratio check.
  public static let defaultMinimumExistingCount: Int = 2

  /// Validates that every enabled record type in `fetchResult` is non-empty and not
  /// suspiciously small relative to `existingCounts`.
  ///
  /// - Parameters:
  ///   - fetchResult: Aggregated records fetched from upstream sources.
  ///   - existingCounts: Existing CloudKit record counts keyed by record type name.
  ///   - options: Pipeline options indicating which record types were enabled.
  ///   - minimumRetentionRatio: Minimum allowed `fetchedCount / existingCount` ratio.
  ///   - minimumExistingCount: Minimum existing count before ratio validation applies.
  /// - Throws: ``SparseSyncError`` if any enabled record type fails validation.
  public static func validate(
    fetchResult: DataSourcePipeline.FetchResult,
    existingCounts: [String: Int],
    options: DataSourcePipeline.Options,
    minimumRetentionRatio: Double = defaultMinimumRetentionRatio,
    minimumExistingCount: Int = defaultMinimumExistingCount
  ) throws {
    guard minimumRetentionRatio.isFinite, (0.0...1.0).contains(minimumRetentionRatio) else {
      throw SparseSyncError.invalidMinimumRetentionRatio(minimumRetentionRatio)
    }

    // A single-source run (--source) intentionally fetches only that source's subset.
    guard options.specificSource == nil else {
      return
    }

    let checks: [(recordType: String, enabled: Bool, fetchedCount: Int)] = [
      (
        RestoreImageRecord.cloudKitRecordType,
        options.includeRestoreImages,
        fetchResult.restoreImages.count
      ),
      (
        XcodeVersionRecord.cloudKitRecordType,
        options.includeXcodeVersions,
        fetchResult.xcodeVersions.count
      ),
      (
        SwiftVersionRecord.cloudKitRecordType,
        options.includeSwiftVersions,
        fetchResult.swiftVersions.count
      ),
      (
        SDKVersionRecord.cloudKitRecordType,
        options.includeXcodeVersions && options.includeSDKVersions,
        fetchResult.sdkVersions.count
      ),
      (
        SimulatorRuntimeRecord.cloudKitRecordType,
        options.includeSimulatorRuntimes,
        fetchResult.simulatorRuntimes.count
      ),
    ]

    // Existing CloudKit records carry no source information, so when a provider that
    // contributes RestoreImages is intentionally excluded (--no-betas, --no-apple-wiki, or
    // a library-level exclusion) the fetched and existing counts are not comparable.
    // The ratio check is skipped for RestoreImages in that case; the empty check still applies.
    let restoreImageSourcesExcluded =
      !options.includeBetaReleases || !options.includeAppleDB || !options.includeTheAppleWiki

    for check in checks where check.enabled {
      if check.fetchedCount == 0 {
        throw SparseSyncError.emptyFetch(recordType: check.recordType)
      }

      if check.recordType == RestoreImageRecord.cloudKitRecordType,
        restoreImageSourcesExcluded
      {
        continue
      }

      let existingCount = existingCounts[check.recordType] ?? 0
      if existingCount >= minimumExistingCount {
        let ratio = Double(check.fetchedCount) / Double(existingCount)
        if ratio < minimumRetentionRatio {
          throw SparseSyncError.sparseFetch(
            recordType: check.recordType,
            fetchedCount: check.fetchedCount,
            existingCount: existingCount,
            minimumRatio: minimumRetentionRatio
          )
        }
      }
    }
  }
}
