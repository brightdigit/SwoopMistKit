//
//  SparseSyncGuardTests.swift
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
internal import SwoopKit
internal import Testing

@testable import SwoopMistKit

@Suite("Sparse Sync Guard Tests")
internal struct SparseSyncGuardTests {
  private let sdkRecord = SDKVersionRecord(
    platform: .iOS,
    version: "27.0",
    buildNumber: "24A340",
    isPrerelease: false,
    releaseDate: Date(timeIntervalSince1970: 1_780_000_000)
  )

  private let runtimeRecord = SimulatorRuntimeRecord(
    platform: .iOS,
    version: "27.2",
    buildNumber: "24B114",
    releaseLabel: .final,
    sdkBuildNumbers: ["24B113"]
  )

  private func normalFetchResult(
    replacedSDKRecordNames: [String] = []
  ) -> DataSourcePipeline.FetchResult {
    DataSourcePipeline.FetchResult(
      restoreImages: [TestFixtures.sonoma1421, TestFixtures.sequoia151],
      xcodeVersions: [TestFixtures.xcode151, TestFixtures.xcode160],
      swiftVersions: [TestFixtures.swift592, TestFixtures.swift61],
      sdkVersions: [sdkRecord],
      simulatorRuntimes: [runtimeRecord],
      replacedSDKVersionRecordNames: replacedSDKRecordNames
    )
  }

  // MARK: - SyncEngine Integration Tests

  @Test("Normal sync writes records and deletes replaced SDKs")
  internal func normalSyncSucceeds() async throws {
    let existing: [String: Set<String>] = [
      RestoreImageRecord.cloudKitRecordType: [TestFixtures.sonoma1421.recordName],
      XcodeVersionRecord.cloudKitRecordType: [TestFixtures.xcode151.recordName],
      SwiftVersionRecord.cloudKitRecordType: [TestFixtures.swift592.recordName],
      SDKVersionRecord.cloudKitRecordType: ["SDKVersion-iOS-stale"],
      SimulatorRuntimeRecord.cloudKitRecordType: [runtimeRecord.recordName],
    ]
    let service = MockSyncCloudKitService(existingRecordNamesByType: existing)
    let pipeline = MockDataSourcePipeline(
      result: .success(normalFetchResult(replacedSDKRecordNames: ["SDKVersion-iOS-stale"]))
    )
    let engine = SyncEngine(cloudKitService: service, pipeline: pipeline)

    let result = try await engine.sync()

    #expect(result.restoreImages.succeeded == 2)
    #expect(result.xcodeVersions.succeeded == 2)
    #expect(result.swiftVersions.succeeded == 2)
    #expect(result.sdkVersions.succeeded == 1)
    #expect(result.simulatorRuntimes.succeeded == 1)
    #expect(result.deletedSDKVersionRecordNames == ["SDKVersion-iOS-stale"])

    let batches = await service.batchOperationsCalled
    let deletes = await service.deletedRecordCalls
    #expect(batches.count == 5)
    #expect(deletes.count == 1)
  }

  @Test("Sparse fetch aborts sync without overwriting or deleting records")
  internal func sparseFetchAbortsWithoutWritesOrDeletes() async {
    let existingXcodeNames = Set((1...10).map { "XcodeVersion-\($0)" })
    let service = MockSyncCloudKitService(
      existingRecordNamesByType: [
        XcodeVersionRecord.cloudKitRecordType: existingXcodeNames,
        SDKVersionRecord.cloudKitRecordType: ["SDKVersion-iOS-stale"],
      ]
    )
    let sparseResult = DataSourcePipeline.FetchResult(
      restoreImages: [TestFixtures.sonoma1421],
      xcodeVersions: [TestFixtures.xcode151],
      swiftVersions: [TestFixtures.swift592],
      sdkVersions: [sdkRecord],
      simulatorRuntimes: [runtimeRecord],
      replacedSDKVersionRecordNames: ["SDKVersion-iOS-stale"]
    )
    let pipeline = MockDataSourcePipeline(result: .success(sparseResult))
    let engine = SyncEngine(cloudKitService: service, pipeline: pipeline)

    await #expect(
      throws: SparseSyncError.sparseFetch(
        recordType: XcodeVersionRecord.cloudKitRecordType,
        fetchedCount: 1,
        existingCount: 10,
        minimumRatio: SparseSyncGuard.defaultMinimumRetentionRatio
      )
    ) {
      try await engine.sync()
    }

    let batches = await service.batchOperationsCalled
    let deletes = await service.deletedRecordCalls
    #expect(batches.isEmpty)
    #expect(deletes.isEmpty)
  }

  @Test("Empty fetch aborts sync without overwriting or deleting records")
  internal func emptyFetchAbortsWithoutWritesOrDeletes() async {
    let service = MockSyncCloudKitService(
      existingRecordNamesByType: [
        SDKVersionRecord.cloudKitRecordType: ["SDKVersion-iOS-stale"]
      ]
    )
    let emptyRuntimesResult = DataSourcePipeline.FetchResult(
      restoreImages: [TestFixtures.sonoma1421],
      xcodeVersions: [TestFixtures.xcode151],
      swiftVersions: [TestFixtures.swift592],
      sdkVersions: [sdkRecord],
      simulatorRuntimes: [],
      replacedSDKVersionRecordNames: ["SDKVersion-iOS-stale"]
    )
    let pipeline = MockDataSourcePipeline(result: .success(emptyRuntimesResult))
    let engine = SyncEngine(cloudKitService: service, pipeline: pipeline)

    await #expect(
      throws: SparseSyncError.emptyFetch(
        recordType: SimulatorRuntimeRecord.cloudKitRecordType
      )
    ) {
      try await engine.sync()
    }

    let batches = await service.batchOperationsCalled
    let deletes = await service.deletedRecordCalls
    #expect(batches.isEmpty)
    #expect(deletes.isEmpty)
  }

  @Test("Failed upstream source aborts sync without overwriting or deleting records")
  internal func failedSourceAbortsWithoutWritesOrDeletes() async {
    let service = MockSyncCloudKitService(
      existingRecordNamesByType: [
        RestoreImageRecord.cloudKitRecordType: [TestFixtures.sonoma1421.recordName],
        SDKVersionRecord.cloudKitRecordType: ["SDKVersion-iOS-stale"],
      ]
    )
    let pipeline = MockDataSourcePipeline(
      result: .failure(MockFetcherError.networkError("Upstream timeout"))
    )
    let engine = SyncEngine(cloudKitService: service, pipeline: pipeline)

    await #expect(throws: MockFetcherError.self) {
      try await engine.sync()
    }

    let batches = await service.batchOperationsCalled
    let deletes = await service.deletedRecordCalls
    #expect(batches.isEmpty)
    #expect(deletes.isEmpty)
  }

  // MARK: - Guard Configuration & Filter Tests

  @Test("Disabled record types are not required by sparse-sync guard")
  internal func disabledTypesAreSkipped() throws {
    let partialResult = DataSourcePipeline.FetchResult(
      restoreImages: [TestFixtures.sonoma1421],
      xcodeVersions: [],
      swiftVersions: [],
      sdkVersions: [],
      simulatorRuntimes: []
    )
    let options = DataSourcePipeline.Options(
      includeRestoreImages: true,
      includeXcodeVersions: false,
      includeSwiftVersions: false,
      includeSDKVersions: false,
      includeSimulatorRuntimes: false
    )

    try SparseSyncGuard.validate(
      fetchResult: partialResult,
      existingCounts: [XcodeVersionRecord.cloudKitRecordType: 50],
      options: options
    )
  }

  @Test("Single-source runs bypass sparse-sync guard")
  internal func specificSourceBypassesGuard() throws {
    let singleSourceResult = DataSourcePipeline.FetchResult(
      restoreImages: [TestFixtures.sonoma1421],
      xcodeVersions: [],
      swiftVersions: [],
      sdkVersions: [],
      simulatorRuntimes: []
    )
    let options = DataSourcePipeline.Options(specificSource: "ipsw.me")

    try SparseSyncGuard.validate(
      fetchResult: singleSourceResult,
      existingCounts: [RestoreImageRecord.cloudKitRecordType: 100],
      options: options
    )
  }

  @Test("Non-finite or out-of-range retention ratios are rejected without writes")
  internal func invalidRetentionRatioAbortsSync() async {
    let service = MockSyncCloudKitService(
      existingRecordNamesByType: [
        XcodeVersionRecord.cloudKitRecordType: Set((1...10).map { "XcodeVersion-\($0)" })
      ]
    )
    let pipeline = MockDataSourcePipeline(result: .success(normalFetchResult()))
    let engine = SyncEngine(cloudKitService: service, pipeline: pipeline)

    for invalidRatio in [Double.nan, .infinity, -.infinity, -0.1, 1.5] {
      var options = SyncEngine.SyncOptions()
      options.minimumRetentionRatio = invalidRatio

      do {
        _ = try await engine.sync(options: options)
        Issue.record("Expected invalidMinimumRetentionRatio for \(invalidRatio)")
      } catch let error as SparseSyncError {
        // Case pattern: NaN != NaN, so the associated value can't be compared with ==.
        if case .invalidMinimumRetentionRatio = error {
          continue
        }
        Issue.record("Wrong SparseSyncError for \(invalidRatio): \(error)")
      } catch {
        Issue.record("Unexpected error for \(invalidRatio): \(error)")
      }
    }

    let batches = await service.batchOperationsCalled
    let deletes = await service.deletedRecordCalls
    #expect(batches.isEmpty)
    #expect(deletes.isEmpty)
  }
}
