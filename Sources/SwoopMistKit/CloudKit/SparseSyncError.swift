//
//  SparseSyncError.swift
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

public import Foundation

/// Error thrown when fetched upstream data is empty or suspiciously small
/// compared to existing CloudKit records.
public enum SparseSyncError: LocalizedError, Equatable, Sendable {
  /// An enabled record type returned zero records from upstream sources.
  case emptyFetch(recordType: String)

  /// An enabled record type returned far fewer records than currently exist in CloudKit.
  case sparseFetch(
    recordType: String,
    fetchedCount: Int,
    existingCount: Int,
    minimumRatio: Double
  )

  /// The configured minimum retention ratio is not a finite number in `0...1`.
  case invalidMinimumRetentionRatio(Double)

  /// Human-readable description of the sparse-sync guard failure.
  public var errorDescription: String? {
    switch self {
    case .emptyFetch(let recordType):
      return
        "Sparse-sync guard aborted sync: fetched 0 \(recordType) records "
        + "from upstream sources."

    case .sparseFetch(let recordType, let fetchedCount, let existingCount, let minimumRatio):
      let minimumPercent = Int((minimumRatio * 100).rounded())
      return
        "Sparse-sync guard aborted sync: fetched \(fetchedCount) \(recordType) record(s), "
        + "which is below \(minimumPercent)% of the \(existingCount) existing CloudKit record(s)."

    case .invalidMinimumRetentionRatio(let ratio):
      return
        "Sparse-sync guard configuration error: minimumRetentionRatio (\(ratio)) "
        + "must be a finite number between 0.0 and 1.0."
    }
  }
}
