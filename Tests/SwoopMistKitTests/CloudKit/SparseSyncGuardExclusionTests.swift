//
//  SparseSyncGuardExclusionTests.swift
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

@Suite("Sparse Sync Guard Source Exclusion Tests")
internal struct SparseSyncGuardExclusionTests {
  private var restoreImageExistingCounts: [String: Int] {
    // 4 stored RestoreImages; a fetch of 1 is 25%, below the default 50% ratio.
    [RestoreImageRecord.cloudKitRecordType: 4]
  }

  private var oneRestoreImageResult: DataSourcePipeline.FetchResult {
    DataSourcePipeline.FetchResult(
      restoreImages: [TestFixtures.sonoma1421],
      xcodeVersions: [],
      swiftVersions: [],
      sdkVersions: [],
      simulatorRuntimes: []
    )
  }

  private func restoreImageOnlyOptions(
    includeBetaReleases: Bool = true,
    includeAppleDB: Bool = true,
    includeTheAppleWiki: Bool = true
  ) -> DataSourcePipeline.Options {
    DataSourcePipeline.Options(
      includeRestoreImages: true,
      includeXcodeVersions: false,
      includeSwiftVersions: false,
      includeSDKVersions: false,
      includeSimulatorRuntimes: false,
      includeBetaReleases: includeBetaReleases,
      includeAppleDB: includeAppleDB,
      includeTheAppleWiki: includeTheAppleWiki
    )
  }

  @Test("Excluded RestoreImage providers skip the RestoreImage ratio check")
  internal func excludedProvidersSkipRestoreImageRatio() throws {
    let optionsList = [
      restoreImageOnlyOptions(includeBetaReleases: false),
      restoreImageOnlyOptions(includeAppleDB: false),
      restoreImageOnlyOptions(includeTheAppleWiki: false),
    ]
    for options in optionsList {
      try SparseSyncGuard.validate(
        fetchResult: oneRestoreImageResult,
        existingCounts: restoreImageExistingCounts,
        options: options
      )
    }
  }

  @Test("Nothing excluded still aborts a sparse RestoreImage fetch")
  internal func noExclusionsKeepsRestoreImageRatio() {
    #expect(
      throws: SparseSyncError.sparseFetch(
        recordType: RestoreImageRecord.cloudKitRecordType,
        fetchedCount: 1,
        existingCount: 4,
        minimumRatio: SparseSyncGuard.defaultMinimumRetentionRatio
      )
    ) {
      try SparseSyncGuard.validate(
        fetchResult: oneRestoreImageResult,
        existingCounts: restoreImageExistingCounts,
        options: restoreImageOnlyOptions()
      )
    }
  }

  @Test("Excluded providers still require a non-empty RestoreImage fetch")
  internal func excludedProvidersStillRejectEmptyFetch() {
    let empty = DataSourcePipeline.FetchResult(
      restoreImages: [],
      xcodeVersions: [],
      swiftVersions: [],
      sdkVersions: [],
      simulatorRuntimes: []
    )
    #expect(
      throws: SparseSyncError.emptyFetch(recordType: RestoreImageRecord.cloudKitRecordType)
    ) {
      try SparseSyncGuard.validate(
        fetchResult: empty,
        existingCounts: restoreImageExistingCounts,
        options: restoreImageOnlyOptions(includeBetaReleases: false)
      )
    }
  }

  @Test("Excluded RestoreImage providers do not relax other record type ratios")
  internal func exclusionDoesNotRelaxOtherTypes() {
    let result = DataSourcePipeline.FetchResult(
      restoreImages: [TestFixtures.sonoma1421],
      xcodeVersions: [TestFixtures.xcode151],
      swiftVersions: [],
      sdkVersions: [],
      simulatorRuntimes: []
    )
    let options = DataSourcePipeline.Options(
      includeRestoreImages: true,
      includeXcodeVersions: true,
      includeSwiftVersions: false,
      includeSDKVersions: false,
      includeSimulatorRuntimes: false,
      includeBetaReleases: false
    )
    #expect(
      throws: SparseSyncError.sparseFetch(
        recordType: XcodeVersionRecord.cloudKitRecordType,
        fetchedCount: 1,
        existingCount: 10,
        minimumRatio: SparseSyncGuard.defaultMinimumRetentionRatio
      )
    ) {
      try SparseSyncGuard.validate(
        fetchResult: result,
        existingCounts: [
          RestoreImageRecord.cloudKitRecordType: 4,
          XcodeVersionRecord.cloudKitRecordType: 10,
        ],
        options: options
      )
    }
  }
}
