//
//  CloudKitAccessDeniedHintTests.swift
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

import Testing

@testable import SwoopMistKit

@Suite("CloudKit ACCESS_DENIED Hint")
internal struct CloudKitAccessDeniedHintTests {
  @Test("No message when nothing was denied")
  internal func noDenials() {
    #expect(CloudKitAccessDeniedHint.message(deniedCount: 0, operation: "save") == nil)
  }

  @Test("Message names the count, operation and Syncer role")
  internal func denials() throws {
    let message = try #require(
      CloudKitAccessDeniedHint.message(deniedCount: 3, operation: "save")
    )
    #expect(message.contains("3 save operation(s)"))
    #expect(message.contains("ACCESS_DENIED"))
    #expect(message.contains("\"Syncer\""))
    #expect(message.contains("CLOUDKIT_ACCESS_SETUP.md"))
  }
}
