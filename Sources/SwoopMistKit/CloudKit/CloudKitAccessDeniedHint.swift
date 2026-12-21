//
//  CloudKitAccessDeniedHint.swift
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

/// Explains CloudKit `ACCESS_DENIED` record failures.
///
/// `schema.ckdb` grants `CREATE` and `WRITE` only to `_creator` and the custom
/// `Syncer` role, so a Server-to-Server key whose account lacks `Syncer` in the
/// target environment gets `ACCESS_DENIED` for every new record. Without this
/// hint the failure shows up only as a failed-operation count.
internal enum CloudKitAccessDeniedHint {
  /// The security role the Server-to-Server key's account needs.
  internal static let roleName = "Syncer"

  /// A console message for `deniedCount` denied operations, or `nil` when none were denied.
  ///
  /// - Parameters:
  ///   - deniedCount: Operations CloudKit rejected with `ACCESS_DENIED`.
  ///   - operation: What was attempted, such as `"save"` or `"delete"`.
  /// - Returns: The message to print, or `nil` when `deniedCount` is zero.
  internal static func message(deniedCount: Int, operation: String) -> String? {
    guard deniedCount > 0 else {
      return nil
    }
    return """
      🔒 CloudKit denied \(deniedCount) \(operation) operation(s) with ACCESS_DENIED. \
      The Server-to-Server key's account needs the "\(roleName)" security role in this \
      environment. See .github/CLOUDKIT_ACCESS_SETUP.md.
      """
  }
}
