//
//  SyncCloudKitServicing.swift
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

internal import MistKit

/// CloudKit service operations required by ``SyncEngine``.
internal protocol SyncCloudKitServicing: RecordManaging, Sendable {
  /// Fetches all existing record names for the given CloudKit record type.
  func fetchExistingRecordNames(recordType: String) async throws -> Set<String>

  /// Executes record operations in batches and returns per-type sync statistics.
  func executeBatchOperations(
    _ operations: [RecordOperation],
    recordType: String,
    classification: OperationClassification
  ) async throws -> SyncEngine.TypeSyncResult

  /// Deletes the named records of the given type from CloudKit.
  func deleteRecords(
    named recordNames: [String],
    recordType: String
  ) async throws -> RecordDeletionResult

  /// Deletes all managed records from CloudKit.
  func deleteAllRecords() async throws
}
