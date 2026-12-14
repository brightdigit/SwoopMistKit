//
//  SyncEngine.swift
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
internal import Logging
public import MistKit
public import SwoopKit

#if canImport(FelinePineSwift)
  internal import FelinePineSwift
#endif

// swiftlint:disable file_length

/// Orchestrates the complete sync process from data sources to CloudKit
///
/// **Tutorial**: This demonstrates the typical flow for CloudKit data syncing:
/// 1. Fetch data from external sources
/// 2. Transform to CloudKit records
/// 3. Batch upload using MistKit
///
/// Use `--verbose` flag to see detailed MistKit API usage.
public struct SyncEngine: Sendable {
  // MARK: - Configuration

  public struct SyncOptions: Sendable {
    public var dryRun: Bool = false
    public var pipelineOptions: DataSourcePipeline.Options = .init()
    public var minimumRetentionRatio: Double = SparseSyncGuard.defaultMinimumRetentionRatio

    public init(
      dryRun: Bool = false,
      pipelineOptions: DataSourcePipeline.Options = .init(),
      minimumRetentionRatio: Double = SparseSyncGuard.defaultMinimumRetentionRatio
    ) {
      self.dryRun = dryRun
      self.pipelineOptions = pipelineOptions
      self.minimumRetentionRatio = minimumRetentionRatio
    }
  }

  // MARK: - Result Types

  public struct SyncResult: Sendable {
    public let restoreImagesCount: Int
    public let xcodeVersionsCount: Int
    public let swiftVersionsCount: Int

    public init(restoreImagesCount: Int, xcodeVersionsCount: Int, swiftVersionsCount: Int) {
      self.restoreImagesCount = restoreImagesCount
      self.xcodeVersionsCount = xcodeVersionsCount
      self.swiftVersionsCount = swiftVersionsCount
    }
  }

  /// Detailed sync result with per-type breakdown of creates/updates/failures
  public struct DetailedSyncResult: Sendable, Codable {
    public let restoreImages: TypeSyncResult
    public let xcodeVersions: TypeSyncResult
    public let swiftVersions: TypeSyncResult
    public let sdkVersions: TypeSyncResult
    public let simulatorRuntimes: TypeSyncResult
    /// `SDKVersion` records deleted because a build from Apple's index replaced them.
    public let deletedSDKVersionRecordNames: [String]

    public init(
      restoreImages: TypeSyncResult,
      xcodeVersions: TypeSyncResult,
      swiftVersions: TypeSyncResult,
      sdkVersions: TypeSyncResult = .empty,
      simulatorRuntimes: TypeSyncResult = .empty,
      deletedSDKVersionRecordNames: [String] = []
    ) {
      self.restoreImages = restoreImages
      self.xcodeVersions = xcodeVersions
      self.swiftVersions = swiftVersions
      self.sdkVersions = sdkVersions
      self.simulatorRuntimes = simulatorRuntimes
      self.deletedSDKVersionRecordNames = deletedSDKVersionRecordNames
    }

    /// Convert to JSON string
    public func toJSON(pretty: Bool = false) throws -> String {
      let encoder = JSONEncoder()
      if pretty {
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
      }
      let data = try encoder.encode(self)
      return String(data: data, encoding: .utf8) ?? ""
    }
  }

  /// Per-type sync statistics
  public struct TypeSyncResult: Sendable, Codable {
    public static let empty = TypeSyncResult(
      created: 0, updated: 0, failed: 0, failedRecordNames: []
    )

    public let created: Int
    public let updated: Int
    public let failed: Int
    public let failedRecordNames: [String]

    public var total: Int {
      created + updated + failed
    }

    public var succeeded: Int {
      created + updated
    }

    public init(created: Int, updated: Int, failed: Int, failedRecordNames: [String]) {
      self.created = created
      self.updated = updated
      self.failed = failed
      self.failedRecordNames = failedRecordNames
    }
  }

  // MARK: - Properties

  internal let cloudKitService: any SyncCloudKitServicing
  internal let pipeline: any DataSourceFetching

  // MARK: - Initialization

  /// Initialize sync engine with CloudKit credentials
  ///
  /// **Flexible Authentication**: Supports both file-based and string-based PEM content:
  /// - `.pemString`: For CI/CD environments (GitHub Actions secrets)
  /// - `.pemFile`: For local development (file on disk)
  ///
  /// **Environment Separation**: Use separate keys for development and production:
  /// - Development: Safe for testing, free API calls, can clear data freely
  /// - Production: Real user data, requires careful key management
  ///
  /// - Parameters:
  ///   - containerIdentifier: CloudKit container ID
  ///   - keyID: Server-to-Server Key ID
  ///   - authMethod: Authentication method (`.pemString` or `.pemFile`)
  ///   - environment: CloudKit environment (.development or .production, defaults to .development)
  ///   - configuration: Fetch configuration for data sources
  /// - Throws: Error if authentication credentials are invalid or missing
  public init(
    containerIdentifier: String,
    keyID: String,
    authMethod: CloudKitAuthMethod,
    environment: Environment = .development,
    configuration: FetchConfiguration = FetchConfiguration.loadFromEnvironment()
  ) throws {
    // Initialize CloudKit service based on auth method
    let service: SwoopMistKitService
    switch authMethod {
    case .pemString(let pem):
      service = try SwoopMistKitService(
        containerIdentifier: containerIdentifier,
        keyID: keyID,
        pemString: pem,
        environment: environment
      )
    case .pemFile(let path):
      service = try SwoopMistKitService(
        containerIdentifier: containerIdentifier,
        keyID: keyID,
        privateKeyPath: path,
        environment: environment
      )
    }

    self.cloudKitService = service
    self.pipeline = DataSourcePipeline(
      configuration: configuration
    )
  }

  /// Initialize sync engine with custom service and pipeline dependencies for testing.
  internal init(
    cloudKitService: any SyncCloudKitServicing,
    pipeline: any DataSourceFetching
  ) {
    self.cloudKitService = cloudKitService
    self.pipeline = pipeline
  }

  // MARK: - Sync Operations

  /// Execute full sync from all data sources to CloudKit
  ///
  /// This method now tracks detailed statistics about creates, updates, and failures
  /// for each record type, providing better visibility into sync operations.
  ///
  /// - Parameter options: Sync options including dry-run mode
  /// - Returns: Detailed sync result with per-type breakdown
  // swiftlint:disable:next function_body_length
  public func sync(options: SyncOptions = SyncOptions()) async throws -> DetailedSyncResult {
    ConsoleOutput.print("\n" + String(repeating: "=", count: 60))
    ConsoleOutput.info("Starting SwoopMistKit CloudKit Sync")
    ConsoleOutput.print(String(repeating: "=", count: 60))
    Self.logger.info("Sync started")

    if options.dryRun {
      ConsoleOutput.info("DRY RUN MODE - No changes will be made to CloudKit")
      Self.logger.info("Sync running in dry-run mode")
    }

    Self.logger.debug(
      "Using MistKit Server-to-Server authentication for bulk record operations"
    )

    // Step 1: Fetch from all data sources
    ConsoleOutput.print("\n📥 Step 1: Fetching data from external sources...")
    Self.logger.debug(
      "Initializing data source pipeline to fetch from ipsw.me, TheAppleWiki, MESU, and other sources"
    )

    let fetchResult = try await pipeline.fetch(options: options.pipelineOptions)

    Self.logger.debug(
      "Data fetch complete. Beginning deduplication and merge phase."
    )
    Self.logger.debug(
      "Multiple data sources may have overlapping data. The pipeline deduplicates by version+build number."
    )

    let totalRecords =
      fetchResult.restoreImages.count + fetchResult.xcodeVersions.count
      + fetchResult.swiftVersions.count + fetchResult.sdkVersions.count
      + fetchResult.simulatorRuntimes.count

    ConsoleOutput.print("\n📊 Data Summary:")
    ConsoleOutput.print("   RestoreImages: \(fetchResult.restoreImages.count)")
    ConsoleOutput.print("   XcodeVersions: \(fetchResult.xcodeVersions.count)")
    ConsoleOutput.print("   SwiftVersions: \(fetchResult.swiftVersions.count)")
    ConsoleOutput.print("   SDKVersions:   \(fetchResult.sdkVersions.count)")
    ConsoleOutput.print("   SimulatorRuntimes: \(fetchResult.simulatorRuntimes.count)")
    ConsoleOutput.print("   ─────────────────────")
    ConsoleOutput.print("   Total: \(totalRecords) records")

    Self.logger.debug(
      "Records ready for CloudKit upload: \(totalRecords) total"
    )

    // Step 2: Sync to CloudKit (unless dry run)
    if !options.dryRun {
      print("\n☁️  Step 2: Syncing to CloudKit...")
      Self.logger.debug(
        "Using MistKit to batch upload records to CloudKit public database"
      )

      // Pre-fetch existing records in parallel
      print("   Pre-fetching existing records for create/update classification...")
      async let existingSwift = cloudKitService.fetchExistingRecordNames(
        recordType: SwiftVersionRecord.cloudKitRecordType
      )
      async let existingRestore = cloudKitService.fetchExistingRecordNames(
        recordType: RestoreImageRecord.cloudKitRecordType
      )
      async let existingXcode = cloudKitService.fetchExistingRecordNames(
        recordType: XcodeVersionRecord.cloudKitRecordType
      )
      async let existingSDK = cloudKitService.fetchExistingRecordNames(
        recordType: SDKVersionRecord.cloudKitRecordType
      )

      // Skip the query when nothing is synced, so a sync without runtimes still works
      // before the SimulatorRuntime record type is deployed.
      let runtimeNames: Set<String> =
        fetchResult.simulatorRuntimes.isEmpty
        ? []
        : try await cloudKitService.fetchExistingRecordNames(
          recordType: SimulatorRuntimeRecord.cloudKitRecordType
        )

      let (swiftNames, restoreNames, xcodeNames, sdkNames) = try await (
        existingSwift, existingRestore, existingXcode, existingSDK
      )

      Self.logger.debug(
        """
        Pre-fetch complete: \(swiftNames.count) Swift, \
        \(restoreNames.count) Restore, \(xcodeNames.count) Xcode, \(sdkNames.count) SDK
        """
      )

      let existingCounts: [String: Int] = [
        RestoreImageRecord.cloudKitRecordType: restoreNames.count,
        XcodeVersionRecord.cloudKitRecordType: xcodeNames.count,
        SwiftVersionRecord.cloudKitRecordType: swiftNames.count,
        SDKVersionRecord.cloudKitRecordType: sdkNames.count,
        SimulatorRuntimeRecord.cloudKitRecordType: runtimeNames.count,
      ]
      try SparseSyncGuard.validate(
        fetchResult: fetchResult,
        existingCounts: existingCounts,
        options: options.pipelineOptions,
        minimumRetentionRatio: options.minimumRetentionRatio
      )

      // Classify operations for each type
      let swiftClassification = OperationClassification(
        proposedRecordNames: fetchResult.swiftVersions.map(\.recordName),
        existingRecordNames: swiftNames
      )
      let restoreClassification = OperationClassification(
        proposedRecordNames: fetchResult.restoreImages.map(\.recordName),
        existingRecordNames: restoreNames
      )
      let xcodeClassification = OperationClassification(
        proposedRecordNames: fetchResult.xcodeVersions.map(\.recordName),
        existingRecordNames: xcodeNames
      )
      let sdkClassification = OperationClassification(
        proposedRecordNames: fetchResult.sdkVersions.map(\.recordName),
        existingRecordNames: sdkNames
      )
      let runtimeClassification = OperationClassification(
        proposedRecordNames: fetchResult.simulatorRuntimes.map(\.recordName),
        existingRecordNames: runtimeNames
      )

      Self.logger.debug(
        "Classification complete. Ready to sync in dependency order."
      )

      // Sync each type with classification tracking (in dependency order)
      // SwiftVersion and RestoreImage first (no dependencies)
      // XcodeVersion next (references the other two)
      // SDKVersion next (references XcodeVersion, and final SDKs before prereleases)
      // SimulatorRuntime last (no references)
      let swiftResult = try await syncRecords(
        fetchResult.swiftVersions,
        classification: swiftClassification
      )
      let restoreResult = try await syncRecords(
        fetchResult.restoreImages,
        classification: restoreClassification
      )
      let xcodeResult = try await syncRecords(
        fetchResult.xcodeVersions,
        classification: xcodeClassification
      )
      let sdkResult = try await syncRecords(
        fetchResult.sdkVersions,
        classification: sdkClassification
      )
      let deletedSDKNames = try await deleteReplacedSDKVersions(
        fetchResult.replacedSDKVersionRecordNames,
        existingRecordNames: sdkNames,
        sdkResult: sdkResult
      )
      let runtimeResult = try await syncRecords(
        fetchResult.simulatorRuntimes,
        classification: runtimeClassification
      )

      print("\n" + String(repeating: "=", count: 60))
      ConsoleOutput.success("Sync completed successfully!")
      print(String(repeating: "=", count: 60))
      Self.logger.info("Sync completed successfully")

      return DetailedSyncResult(
        restoreImages: restoreResult,
        xcodeVersions: xcodeResult,
        swiftVersions: swiftResult,
        sdkVersions: sdkResult,
        simulatorRuntimes: runtimeResult,
        deletedSDKVersionRecordNames: deletedSDKNames
      )
    } else {
      try SparseSyncGuard.validate(
        fetchResult: fetchResult,
        existingCounts: [:],
        options: options.pipelineOptions,
        minimumRetentionRatio: options.minimumRetentionRatio
      )

      print("\n⏭️  Step 2: Skipped (dry run)")
      print("   Would sync:")
      print("   • \(fetchResult.restoreImages.count) restore images")
      print("   • \(fetchResult.xcodeVersions.count) Xcode versions")
      print("   • \(fetchResult.swiftVersions.count) Swift versions")
      print("   • \(fetchResult.sdkVersions.count) SDK versions")
      print("   • \(fetchResult.simulatorRuntimes.count) simulator runtimes")
      let replaced = fetchResult.replacedSDKVersionRecordNames
      if !replaced.isEmpty {
        print("   Would delete, where they exist, \(replaced.count) replaced SDK version(s):")
        for name in replaced {
          print("   • \(name)")
        }
      }
      Self.logger.debug(
        "Dry run mode: No CloudKit operations performed"
      )

      print("\n" + String(repeating: "=", count: 60))
      ConsoleOutput.success("Dry run completed!")
      print(String(repeating: "=", count: 60))

      // Return empty result for dry run
      return DetailedSyncResult(
        restoreImages: .empty,
        xcodeVersions: .empty,
        swiftVersions: .empty,
        sdkVersions: .empty,
        simulatorRuntimes: .empty
      )
    }
  }

  /// Helper method to sync one record type
  ///
  /// This replaces the use of MistKit's `syncAllRecords()` extension method,
  /// giving us full control over result tracking.
  ///
  /// - Parameters:
  ///   - records: Records to sync
  ///   - classification: Classification of operations as creates vs updates
  /// - Returns: Sync result for this record type
  private func syncRecords<T: CloudKitRecord>(
    _ records: [T],
    classification: OperationClassification
  ) async throws -> TypeSyncResult {
    guard !records.isEmpty else {
      return TypeSyncResult(created: 0, updated: 0, failed: 0, failedRecordNames: [])
    }

    let operations = records.map { record in
      RecordOperation(
        operationType: .forceReplace,
        recordType: T.cloudKitRecordType,
        recordName: record.recordName,
        fields: record.toCloudKitFields()
      )
    }

    return try await cloudKitService.executeBatchOperations(
      operations,
      recordType: T.cloudKitRecordType,
      classification: classification
    )
  }

  /// Delete all records from CloudKit
  public func clear() async throws {
    ConsoleOutput.print("\n" + String(repeating: "=", count: 60))
    ConsoleOutput.info("Clearing all CloudKit data")
    ConsoleOutput.print(String(repeating: "=", count: 60))
    Self.logger.info("Clearing all CloudKit records")

    try await cloudKitService.deleteAllRecords()

    ConsoleOutput.print("\n" + String(repeating: "=", count: 60))
    ConsoleOutput.success("Clear completed successfully!")
    ConsoleOutput.print(String(repeating: "=", count: 60))
    Self.logger.info("Clear completed successfully")
  }
}

// MARK: - Loggable Conformance
extension SyncEngine: Loggable {
  public static let loggingCategory: SwoopLogging.Category = .application
}
// swiftlint:enable file_length
