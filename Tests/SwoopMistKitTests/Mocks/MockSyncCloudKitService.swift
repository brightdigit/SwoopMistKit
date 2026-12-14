//
//  MockSyncCloudKitService.swift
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

@testable import SwoopMistKit

/// Mock ``SyncCloudKitServicing`` actor for verifying ``SyncEngine`` writes and deletes.
internal actor MockSyncCloudKitService: SyncCloudKitServicing {
  private let existingRecordNamesByType: [String: Set<String>]
  internal private(set) var batchOperationsCalled: [(recordType: String, count: Int)] = []
  internal private(set) var deletedRecordCalls: [(recordType: String, names: [String])] = []
  internal private(set) var deleteAllCalled: Bool = false

  internal init(existingRecordNamesByType: [String: Set<String>] = [:]) {
    self.existingRecordNamesByType = existingRecordNamesByType
  }

  internal func queryAllRecords(recordType _: String) async throws -> [RecordInfo] {
    []
  }

  internal func fetchExistingRecordNames(recordType: String) async throws -> Set<String> {
    existingRecordNamesByType[recordType] ?? []
  }

  internal func executeBatchOperations(_ operations: [RecordOperation]) async throws {
    batchOperationsCalled.append(
      (recordType: operations.first?.recordType ?? "", count: operations.count))
  }

  internal func executeBatchOperations(
    _ operations: [RecordOperation],
    recordType: String,
    classification: OperationClassification
  ) async throws -> SyncEngine.TypeSyncResult {
    batchOperationsCalled.append((recordType: recordType, count: operations.count))
    return SyncEngine.TypeSyncResult(
      created: classification.creates.count,
      updated: classification.updates.count,
      failed: 0,
      failedRecordNames: []
    )
  }

  internal func deleteRecords(
    named recordNames: [String],
    recordType: String
  ) async throws -> RecordDeletionResult {
    deletedRecordCalls.append((recordType: recordType, names: recordNames))
    var result = RecordDeletionResult()
    result.deleted = recordNames.count
    return result
  }

  internal func deleteAllRecords() async throws {
    deleteAllCalled = true
  }
}
