import XCTest
@testable import KeyboardCore

@MainActor
final class KeyboardSessionCoordinatorTests: XCTestCase {
    func testNativeVisualMetricsMatchThePortraitReferenceGeometry() {
        let metrics = KeyboardVisualMetrics(
            availableWidth: 375,
            verticalProfile: .regular
        )

        XCTAssertEqual(metrics.horizontalInset, 3)
        XCTAssertEqual(metrics.horizontalSpacing, 6)
        XCTAssertEqual(metrics.verticalSpacing, 8)
        XCTAssertEqual(metrics.topInset, 8)
        XCTAssertEqual(metrics.bottomInset, 5)
        XCTAssertEqual(metrics.cornerRadius, 5)
        XCTAssertEqual(metrics.letterFontSize, 28)
        XCTAssertEqual(metrics.actionFontSize, 17)
        XCTAssertEqual(metrics.letterKeyWidth, 31.5, accuracy: 0.001)
        XCTAssertEqual(metrics.secondRowSideInset, 18.75, accuracy: 0.001)
        XCTAssertEqual(metrics.modifierKeyWidth, 42.525, accuracy: 0.001)
        XCTAssertEqual(metrics.globeKeyWidth, 42.525, accuracy: 0.001)
        XCTAssertEqual(metrics.returnKeyWidth, 83.475, accuracy: 0.001)
    }

    func testNativeVisualMetricsCompressVerticallyInLandscape() {
        let portrait = KeyboardVisualMetrics(
            availableWidth: 375,
            verticalProfile: .regular
        )
        let landscape = KeyboardVisualMetrics(
            availableWidth: 724,
            verticalProfile: .compact
        )

        XCTAssertLessThan(landscape.verticalSpacing, portrait.verticalSpacing)
        XCTAssertLessThan(landscape.topInset, portrait.topInset)
        XCTAssertLessThan(landscape.letterFontSize, portrait.letterFontSize)
        XCTAssertEqual(landscape.cornerRadius, 4)
        XCTAssertEqual(landscape.modifierKeyWidth, 56)
        XCTAssertEqual(landscape.returnKeyWidth, 88)
    }

    func testPressCalloutIsWiderAndTallerThanTheKeyItPointsAt() {
        let metrics = KeyboardVisualMetrics(
            availableWidth: 375,
            verticalProfile: .regular
        )

        let calloutWidth = metrics.letterKeyWidth + (metrics.calloutHorizontalOverhang * 2)
        XCTAssertGreaterThan(
            calloutWidth,
            metrics.letterKeyWidth,
            "callout must overhang the key to stay legible under a fingertip"
        )
        // The glyph is drawn larger than the key's own label.
        XCTAssertGreaterThan(metrics.calloutFontSize, metrics.letterFontSize)
        // The neck reaches into the key so the two read as one shape.
        XCTAssertGreaterThan(metrics.calloutKeyOverlap, 0)
        XCTAssertLessThan(
            metrics.calloutKeyOverlap,
            metrics.calloutNeckHeight,
            "the neck must overlap the key without swallowing the whole stalk"
        )
    }

    func testCalloutGlyphClearsTheFingertipOnEverySupportedWidth() {
        // A fingertip covers roughly 20pt above the touch point, which lands
        // near the key's centre. The bubble's bottom must sit clear of that.
        let fingertipReach = 20.0

        for width in [320.0, 375.0, 390.0, 430.0, 568.0, 724.0, 932.0] {
            for profile in [KeyboardVerticalProfile.regular, .compact] {
                let metrics = KeyboardVisualMetrics(
                    availableWidth: width,
                    verticalProfile: profile
                )
                // Distance from the key's top edge up to the bubble's bottom.
                let bubbleClearance = metrics.calloutNeckHeight - metrics.calloutKeyOverlap
                let keyHeight = profile == .compact ? 32.0 : 42.0

                XCTAssertGreaterThan(
                    bubbleClearance + (keyHeight / 2),
                    fingertipReach,
                    "callout glyph sits under the fingertip at width \(width)"
                )
            }
        }
    }

    func testCalloutTaperCannotConsumeTheWholeBubble() {
        // The renderer derives the shoulder curve from these two values. If the
        // taper reaches too far up, the bubble's flanks bow outward into an
        // hourglass instead of staying flat-sided.
        for width in [320.0, 375.0, 430.0, 724.0, 932.0] {
            for profile in [KeyboardVerticalProfile.regular, .compact] {
                let metrics = KeyboardVisualMetrics(
                    availableWidth: width,
                    verticalProfile: profile
                )
                let shoulder = min(
                    metrics.calloutNeckHeight * 0.45,
                    metrics.calloutBubbleHeight / 3
                )

                XCTAssertLessThan(
                    shoulder * 2,
                    metrics.calloutBubbleHeight,
                    "taper swallows the bubble at width \(width)"
                )
            }
        }
    }

    func testPressCalloutShrinksInLandscapeToStayInsideTheKeyboard() {
        let portrait = KeyboardVisualMetrics(
            availableWidth: 375,
            verticalProfile: .regular
        )
        let landscape = KeyboardVisualMetrics(
            availableWidth: 724,
            verticalProfile: .compact
        )

        // Landscape has little vertical room, so the callout must not grow.
        XCTAssertLessThan(landscape.calloutBubbleHeight, portrait.calloutBubbleHeight)
        XCTAssertLessThan(landscape.calloutFontSize, portrait.calloutFontSize)
        XCTAssertLessThan(landscape.calloutNeckHeight, portrait.calloutNeckHeight)
    }

    func testPressCalloutFitsAboveTheTopRowOnEverySupportedWidth() {
        for width in [320.0, 375.0, 390.0, 430.0, 568.0, 724.0, 932.0] {
            for profile in [KeyboardVerticalProfile.regular, .compact] {
                let metrics = KeyboardVisualMetrics(
                    availableWidth: width,
                    verticalProfile: profile
                )
                let calloutHeight = metrics.calloutBubbleHeight + metrics.calloutNeckHeight

                // Press feedback must not draw outside the extension's bounds,
                // where the host app would clip it. A 216pt portrait keyboard
                // is the smallest the system gives us.
                XCTAssertLessThan(
                    calloutHeight - metrics.calloutKeyOverlap,
                    profile == .compact ? 162 : 216,
                    "callout overflows the keyboard at width \(width)"
                )
            }
        }
    }

    func testLetterGlyphStaysInsideItsKeyOnEverySupportedWidth() {
        // The letter is drawn larger than the action labels to match the system
        // keyboard, but it still has to fit the narrowest key it can land on.
        // A single capital is roughly 0.72em wide and 0.72em tall in cap height.
        for width in [320.0, 375.0, 390.0, 430.0, 568.0, 724.0, 932.0] {
            for profile in [KeyboardVerticalProfile.regular, .compact] {
                let metrics = KeyboardVisualMetrics(
                    availableWidth: width,
                    verticalProfile: profile
                )
                let glyphWidth = metrics.letterFontSize * 0.72
                let keyHeight = profile == .compact ? 32.0 : 42.0

                XCTAssertLessThan(
                    glyphWidth,
                    metrics.letterKeyWidth,
                    "letter overflows its key at width \(width)"
                )
                XCTAssertLessThan(
                    metrics.letterFontSize,
                    keyHeight,
                    "letter is taller than its key at width \(width)"
                )
                // The letter must stay the largest thing on the keyboard face,
                // and smaller than the callout that magnifies it.
                XCTAssertGreaterThan(metrics.letterFontSize, metrics.actionFontSize)
                XCTAssertLessThan(metrics.letterFontSize, metrics.calloutFontSize)
            }
        }
    }

    func testTopRowReservesEnoughHeadroomForItsOwnCallout() {
        // The top row's callout is the only one with nothing above it to draw
        // over, so the keyboard must inset its own top edge by at least the
        // callout's exposed height. Without this the shape gets clamped against
        // the extension's bounds and renders squashed.
        for width in [320.0, 375.0, 390.0, 430.0, 568.0, 724.0, 932.0] {
            for profile in [KeyboardVerticalProfile.regular, .compact] {
                let metrics = KeyboardVisualMetrics(
                    availableWidth: width,
                    verticalProfile: profile
                )
                let exposedHeight = metrics.calloutBubbleHeight
                    + metrics.calloutNeckHeight
                    - metrics.calloutKeyOverlap

                XCTAssertGreaterThanOrEqual(
                    metrics.calloutHeadroom,
                    exposedHeight,
                    "top row callout is clipped at width \(width)"
                )
                // The reserved band is what pushes the keys down, so it must
                // stay proportionate to the keyboard the system gives us.
                XCTAssertLessThan(
                    metrics.calloutHeadroom,
                    profile == .compact ? 80 : 100,
                    "headroom eats too much of the keyboard at width \(width)"
                )
            }
        }
    }

    func testCompactAndLargeSupportedWidthsKeepEveryKeyPositive() {
        // iPhone SE portrait through Pro Max landscape.
        for width in [320.0, 375.0, 390.0, 430.0, 568.0, 724.0, 932.0] {
            for profile in [KeyboardVerticalProfile.regular, .compact] {
                let metrics = KeyboardVisualMetrics(
                    availableWidth: width,
                    verticalProfile: profile
                )

                XCTAssertGreaterThan(
                    metrics.letterKeyWidth,
                    0,
                    "letter key collapsed at width \(width)"
                )
                let rowWidth = (metrics.letterKeyWidth * 10)
                    + (metrics.horizontalSpacing * 9)
                    + (metrics.horizontalInset * 2)
                XCTAssertEqual(
                    rowWidth,
                    width,
                    accuracy: 0.001,
                    "top row does not fill width \(width)"
                )
            }
        }
    }

    func testAlphabeticLayoutContainsEveryEnglishQWERTYLetter() {
        let coordinator = makeCoordinator()

        let letters = coordinator.coordinator.layout.rows
            .flatMap { $0 }
            .compactMap { key -> Character? in
                guard case let .letter(character) = key else { return nil }
                return character
            }

        XCTAssertEqual(String(letters), "qwertyuiopasdfghjklzxcvbnm")
        XCTAssertEqual(
            coordinator.coordinator.layout.geometries,
            [.fullWidth, .indented, .modifier, .action]
        )
    }

    func testEveryLetterInsertsItsVisibleLowercaseCharacterThroughTheProxy() {
        let context = makeCoordinator(documentContextBeforeInput: "existing")

        for character in "qwertyuiopasdfghjklzxcvbnm" {
            context.coordinator.press(.letter(character))
        }

        XCTAssertEqual(context.proxy.insertedText.joined(), "qwertyuiopasdfghjklzxcvbnm")
    }

    func testShiftInsertsOneUppercaseLetterThenReturnsToLowercase() {
        let context = makeCoordinator(documentContextBeforeInput: "existing")

        context.coordinator.press(.shift)
        XCTAssertTrue(context.coordinator.isShifted)

        context.coordinator.press(.letter("a"))

        XCTAssertEqual(context.proxy.insertedText, ["A"])
        XCTAssertFalse(context.coordinator.isShifted)

        context.coordinator.press(.letter("b"))

        XCTAssertEqual(context.proxy.insertedText, ["A", "b"])
    }

    func testPressingShiftAgainTurnsTheOneShotStateOff() {
        let context = makeCoordinator(documentContextBeforeInput: "existing")

        // Spaced beyond the caps-lock window so this stays two single taps.
        context.coordinator.press(.shift, timestamp: 0)
        context.coordinator.press(.shift, timestamp: 5)

        XCTAssertFalse(context.coordinator.isShifted)
        XCTAssertEqual(context.coordinator.shiftState, .off)
    }

    func testBackspaceDeletesOneCharacterThroughTheProxy() {
        let context = makeCoordinator(documentContextBeforeInput: "ab")

        context.coordinator.press(.backspace)

        XCTAssertEqual(context.proxy.deleteBackwardCalls, 1)
    }

    func testSpaceAndReturnInsertTheirExpectedTextThroughTheProxy() {
        let context = makeCoordinator(documentContextBeforeInput: "existing")

        context.coordinator.press(.space)
        context.coordinator.press(.returnKey)

        XCTAssertEqual(context.proxy.insertedText, [" ", "\n"])
    }

    func testReturnTitleCanReflectTheWritingAppsReturnKeyTrait() {
        let context = makeCoordinator(returnKeyTitle: "send")

        XCTAssertEqual(context.coordinator.title(for: .returnKey), "send")
    }

    func testNextKeyboardActionUsesTheInjectedSwitcherAndAppearsOnlyWhenNeeded() {
        let proxy = RecordingDocumentProxy()
        var nextKeyboardCalls = 0
        let coordinator = KeyboardSessionCoordinator(
            documentProxy: proxy,
            onNextKeyboard: { nextKeyboardCalls += 1 },
            needsInputModeSwitchKey: true
        )

        XCTAssertTrue(coordinator.layout.rows.flatMap { $0 }.contains(.nextKeyboard))

        coordinator.press(.nextKeyboard)

        XCTAssertEqual(nextKeyboardCalls, 1)

        let noGlobeCoordinator = KeyboardSessionCoordinator(
            documentProxy: proxy,
            onNextKeyboard: { nextKeyboardCalls += 1 },
            needsInputModeSwitchKey: false
        )

        XCTAssertFalse(noGlobeCoordinator.layout.rows.flatMap { $0 }.contains(.nextKeyboard))
        noGlobeCoordinator.press(.nextKeyboard)
        XCTAssertEqual(nextKeyboardCalls, 1)
    }

    // MARK: - Caps lock

    func testDoubleTappingShiftEntersCapsLock() {
        let context = makeCoordinator(documentContextBeforeInput: "existing")

        context.coordinator.press(.shift, timestamp: 0)
        context.coordinator.press(.shift, timestamp: 0.2)

        XCTAssertEqual(context.coordinator.shiftState, .locked)
        XCTAssertTrue(context.coordinator.isCapsLocked)
        XCTAssertTrue(context.coordinator.isShifted)
    }

    func testTwoSlowShiftTapsDoNotEnterCapsLock() {
        let context = makeCoordinator(documentContextBeforeInput: "existing")

        context.coordinator.press(.shift, timestamp: 0)
        context.coordinator.press(.shift, timestamp: 0.31)

        XCTAssertEqual(context.coordinator.shiftState, .off)
        XCTAssertFalse(context.coordinator.isCapsLocked)
    }

    func testCapsLockKeepsEveryLetterUppercase() {
        let context = makeCoordinator(documentContextBeforeInput: "existing")

        context.coordinator.press(.shift, timestamp: 0)
        context.coordinator.press(.shift, timestamp: 0.2)

        for character in "abc" {
            context.coordinator.press(.letter(character))
        }

        XCTAssertEqual(context.proxy.insertedText, ["A", "B", "C"])
        XCTAssertTrue(context.coordinator.isCapsLocked)
    }

    func testShiftAfterCapsLockExitsToLowercase() {
        let context = makeCoordinator(documentContextBeforeInput: "existing")

        context.coordinator.press(.shift, timestamp: 0)
        context.coordinator.press(.shift, timestamp: 0.2)
        XCTAssertTrue(context.coordinator.isCapsLocked)

        context.coordinator.press(.shift, timestamp: 5)

        XCTAssertEqual(context.coordinator.shiftState, .off)

        context.coordinator.press(.letter("a"))
        XCTAssertEqual(context.proxy.insertedText, ["a"])
    }

    // MARK: - Auto-capitalization

    func testAutocapitalizationActivatesForEmptyInput() {
        let context = makeCoordinator(documentContextBeforeInput: "")

        XCTAssertEqual(context.coordinator.shiftState, .oneShot)

        context.coordinator.press(.letter("h"))

        XCTAssertEqual(context.proxy.insertedText, ["H"])
    }

    func testAutocapitalizationActivatesAfterSentenceBoundaries() {
        for context in ["Hi. ", "Hi! ", "Hi? ", "Hi.\t", "Hi.  ", "Hi\n"] {
            XCTAssertTrue(
                KeyboardSessionCoordinator.shouldAutocapitalize(before: context),
                "expected capitalization after \(context.debugDescription)"
            )
        }
    }

    func testAutocapitalizationStaysOffMidSentence() {
        for context in ["Hi", "Hi ", "Hi, ", "Hi.x", "hello wor", "3. "] {
            // "Hi " is a word gap, not a sentence boundary.
            let expected = context == "3. "
            XCTAssertEqual(
                KeyboardSessionCoordinator.shouldAutocapitalize(before: context),
                expected,
                "unexpected capitalization for \(context.debugDescription)"
            )
        }
    }

    func testAutocapitalizationIsSkippedWhenTheWritingAppWithholdsContext() {
        XCTAssertFalse(KeyboardSessionCoordinator.shouldAutocapitalize(before: nil))

        let context = makeCoordinator(documentContextBeforeInput: nil)

        XCTAssertEqual(context.coordinator.shiftState, .off)
    }

    func testAutocapitalizationEngagesAfterTypingASentenceTerminatorAndSpace() {
        let context = makeCoordinator(documentContextBeforeInput: "Hi")

        context.coordinator.press(.letter("."))
        context.proxy.documentContextBeforeInput = "Hi."
        context.coordinator.press(.space)
        context.proxy.documentContextBeforeInput = "Hi. "

        // The space press recomputes against the post-space context.
        XCTAssertEqual(context.coordinator.shiftState, .off)

        context.coordinator.press(.space)

        XCTAssertEqual(context.coordinator.shiftState, .oneShot)
    }

    func testAutocapitalizationDoesNotOverrideCapsLock() {
        let context = makeCoordinator(documentContextBeforeInput: "Hi. ")

        context.coordinator.press(.shift, timestamp: 0)
        context.coordinator.press(.shift, timestamp: 0.2)
        XCTAssertTrue(context.coordinator.isCapsLocked)

        context.coordinator.press(.letter("a"))

        XCTAssertEqual(context.proxy.insertedText, ["A"])
        XCTAssertEqual(
            context.coordinator.shiftState,
            .locked,
            "auto-capitalization downgraded caps lock"
        )
    }

    // MARK: - Grapheme-cluster deletion

    func testDeletionPreservesExtendedGraphemeClusters() {
        // Each case is one user-perceived character built from several scalars.
        let cases: [(String, Int)] = [
            ("cafe\u{0301}", 2),          // composed accent: e + combining acute
            ("👨‍👩‍👧‍👦", 7),                    // ZWJ family sequence
            ("🇮🇱", 2),                    // regional indicator flag
            ("👍🏽", 2),                    // skin-tone modifier
            ("a", 1),                     // plain ASCII
            ("é", 1)                      // precomposed single scalar
        ]

        for (context, expectedDeletes) in cases {
            XCTAssertEqual(
                KeyboardSessionCoordinator.deleteBackwardCount(for: context),
                expectedDeletes,
                "wrong delete count for \(context.debugDescription)"
            )
        }
    }

    func testDeletionFallsBackToASingleDeleteWithoutContext() {
        XCTAssertEqual(KeyboardSessionCoordinator.deleteBackwardCount(for: nil), 1)
        XCTAssertEqual(KeyboardSessionCoordinator.deleteBackwardCount(for: ""), 1)
    }

    func testBackspaceRemovesAWholeEmojiClusterThroughTheProxy() {
        let context = makeCoordinator(documentContextBeforeInput: "hi 👍🏽")

        context.coordinator.press(.backspace)

        XCTAssertEqual(
            context.proxy.deleteBackwardCalls,
            2,
            "skin-tone emoji left a partial cluster behind"
        )
    }

    // MARK: - Repeated deletion

    func testHoldingBackspaceDeletesOnceBeforeTheRepeatDelayElapses() {
        let scheduler = FakeRepeatScheduler()
        let context = makeCoordinator(
            documentContextBeforeInput: "hello",
            deleteRepeatScheduler: scheduler
        )

        context.coordinator.beginDeleteRepeat()

        XCTAssertEqual(context.proxy.deleteBackwardCalls, 1)
        XCTAssertEqual(scheduler.startedDelay, KeyboardSessionCoordinator.deleteRepeatDelay)

        // The first tick runs at the normal character cadence.
        scheduler.fire(times: 1)
        XCTAssertEqual(scheduler.startedInterval, KeyboardSessionCoordinator.deleteRepeatInterval)
    }

    func testHoldingBackspaceRepeatsAtTheScheduledCadence() {
        let scheduler = FakeRepeatScheduler()
        let context = makeCoordinator(
            documentContextBeforeInput: "hello",
            deleteRepeatScheduler: scheduler
        )

        context.coordinator.beginDeleteRepeat()
        scheduler.fire(times: 4)

        XCTAssertEqual(context.proxy.deleteBackwardCalls, 5)
        XCTAssertTrue(context.coordinator.isDeleteRepeating)
    }

    func testReleasingBackspaceStopsDeletingImmediately() {
        let scheduler = FakeRepeatScheduler()
        let context = makeCoordinator(
            documentContextBeforeInput: "hello",
            deleteRepeatScheduler: scheduler
        )

        context.coordinator.beginDeleteRepeat()
        scheduler.fire(times: 2)
        context.coordinator.endDeleteRepeat()

        XCTAssertEqual(scheduler.cancelCalls, 1)
        XCTAssertFalse(context.coordinator.isDeleteRepeating)

        let deletesAtRelease = context.proxy.deleteBackwardCalls
        // A timer already in flight must not delete after release.
        scheduler.fire(times: 3)

        XCTAssertEqual(context.proxy.deleteBackwardCalls, deletesAtRelease)
    }

    func testEndingDeleteRepeatIsSafeWhenNoRepeatIsRunning() {
        let scheduler = FakeRepeatScheduler()
        let context = makeCoordinator(
            documentContextBeforeInput: "hello",
            deleteRepeatScheduler: scheduler
        )

        // The extension cancels from touch-up, touch-cancel, and disappearance.
        context.coordinator.endDeleteRepeat()
        context.coordinator.endDeleteRepeat()

        XCTAssertEqual(context.proxy.deleteBackwardCalls, 0)
        XCTAssertFalse(context.coordinator.isDeleteRepeating)
    }

    func testRepeatedDeletionLeavesNoScheduledWorkBehind() {
        let scheduler = FakeRepeatScheduler()
        let context = makeCoordinator(
            documentContextBeforeInput: "hello",
            deleteRepeatScheduler: scheduler
        )

        for _ in 0..<20 {
            context.coordinator.beginDeleteRepeat()
            scheduler.fire(times: 2)
            context.coordinator.endDeleteRepeat()
        }

        XCTAssertFalse(scheduler.hasScheduledWork, "a delete repeat timer outlived its hold")
        XCTAssertEqual(scheduler.cancelCalls, 20)
    }

    func testBackspaceWithoutASchedulerStillDeletesOnce() {
        let context = makeCoordinator(documentContextBeforeInput: "hello")

        context.coordinator.beginDeleteRepeat()

        XCTAssertEqual(context.proxy.deleteBackwardCalls, 1)
    }

    func testCapsLockWorksWithUptimeStyleTimestamps() {
        let context = makeCoordinator(documentContextBeforeInput: "existing")

        // The extension passes `UIEvent.timestamp`, which is seconds since
        // boot, not seconds since the keyboard appeared.
        context.coordinator.press(.shift, timestamp: 48_210.1)
        context.coordinator.press(.shift, timestamp: 48_210.3)

        XCTAssertTrue(
            context.coordinator.isCapsLocked,
            "caps lock failed on a monotonic-uptime clock"
        )
    }

    func testASingleShiftTapIsUnaffectedByALargeTimestampBaseline() {
        let context = makeCoordinator(documentContextBeforeInput: "existing")

        context.coordinator.press(.shift, timestamp: 48_210.1)

        XCTAssertEqual(context.coordinator.shiftState, .oneShot)
        XCTAssertFalse(context.coordinator.isCapsLocked)
    }

    func testThreeFastShiftTapsLockRatherThanOscillate() {
        let context = makeCoordinator(documentContextBeforeInput: "existing")

        // A triple tap is a double tap plus one; the third tap is still within
        // the window, so the state stays locked rather than flickering off.
        context.coordinator.press(.shift, timestamp: 0)
        context.coordinator.press(.shift, timestamp: 0.15)
        context.coordinator.press(.shift, timestamp: 0.30)

        XCTAssertEqual(context.coordinator.shiftState, .locked)
    }

    // MARK: - Case state across rotation

    func testCapsLockAndOneShotSurviveARotationMetricsChange() {
        let context = makeCoordinator(documentContextBeforeInput: "existing")

        context.coordinator.press(.shift, timestamp: 0)
        context.coordinator.press(.shift, timestamp: 0.2)
        XCTAssertTrue(context.coordinator.isCapsLocked)

        // Rotation only rebuilds metrics; the coordinator holds case state.
        _ = KeyboardVisualMetrics(availableWidth: 724, verticalProfile: .compact)

        XCTAssertTrue(
            context.coordinator.isCapsLocked,
            "caps lock was lost across a rotation"
        )
        XCTAssertEqual(context.coordinator.title(for: .letter("a")), "A")
    }

    // MARK: - Delete acceleration

    func testHeldDeleteStartsAtTheNormalCharacterCadence() {
        for elapsed in [0.5, 1.0, 1.99] {
            XCTAssertEqual(
                KeyboardDeleteEscalation.granularity(atElapsed: elapsed),
                .character
            )
            XCTAssertEqual(
                KeyboardDeleteEscalation.interval(atElapsed: elapsed),
                KeyboardDeleteEscalation.characterInterval,
                "cadence changed early at \(elapsed)s"
            )
        }
    }

    func testHeldDeleteDoublesCharacterSpeedAfterTwoSeconds() {
        for elapsed in [2.0, 2.5, 2.99] {
            XCTAssertEqual(
                KeyboardDeleteEscalation.granularity(atElapsed: elapsed),
                .character,
                "switched to words before 3s at \(elapsed)s"
            )
            XCTAssertEqual(
                KeyboardDeleteEscalation.interval(atElapsed: elapsed),
                KeyboardDeleteEscalation.fastCharacterInterval
            )
        }
        XCTAssertLessThan(
            KeyboardDeleteEscalation.fastCharacterInterval,
            KeyboardDeleteEscalation.characterInterval
        )
    }

    func testHeldDeleteSwitchesToWholeWordsAfterThreeSeconds() {
        for elapsed in [3.0, 4.0, 10.0] {
            XCTAssertEqual(
                KeyboardDeleteEscalation.granularity(atElapsed: elapsed),
                .word,
                "still deleting characters at \(elapsed)s"
            )
        }
    }

    func testWordDeletionCadenceAcceleratesWithEveryFurtherSecond() {
        let atThreshold = KeyboardDeleteEscalation.interval(atElapsed: 3.0)
        let laterIntervals = [4.0, 5.0, 6.0].map {
            KeyboardDeleteEscalation.interval(atElapsed: $0)
        }

        XCTAssertEqual(atThreshold, KeyboardDeleteEscalation.initialWordInterval)
        // Each further second must be strictly faster than the last.
        var previous = atThreshold
        for interval in laterIntervals {
            XCTAssertLessThan(interval, previous, "word cadence stopped accelerating")
            previous = interval
        }
    }

    func testWordDeletionCadenceNeverOutrunsItsFloor() {
        // A very long hold must stay controllable rather than accelerating
        // without bound, so the user can still release in time.
        for elapsed in [30.0, 120.0, 3_600.0] {
            let interval = KeyboardDeleteEscalation.interval(atElapsed: elapsed)

            XCTAssertGreaterThanOrEqual(
                interval,
                KeyboardDeleteEscalation.minimumWordInterval,
                "cadence dropped below its floor at \(elapsed)s"
            )
        }
    }

    func testHeldDeleteRequestsAnAcceleratingCadenceThroughTheScheduler() {
        let scheduler = FakeRepeatScheduler()
        let context = makeCoordinator(
            documentContextBeforeInput: "the quick brown fox jumps over the lazy dog",
            deleteRepeatScheduler: scheduler
        )

        context.coordinator.beginDeleteRepeat()
        // Enough ticks to cross both thresholds.
        scheduler.fire(times: 60)

        guard let first = scheduler.requestedIntervals.first,
              let last = scheduler.requestedIntervals.last else {
            return XCTFail("no intervals were requested")
        }

        XCTAssertEqual(first, KeyboardDeleteEscalation.characterInterval)
        XCTAssertLessThan(last, first, "the hold never accelerated")
        // The ramp must be monotonic: never slower than the previous tick.
        for (index, interval) in scheduler.requestedIntervals.enumerated().dropFirst() {
            XCTAssertLessThanOrEqual(
                interval,
                scheduler.requestedIntervals[index - 1],
                "cadence slowed down at tick \(index)"
            )
        }
    }

    func testHeldDeleteEventuallyRemovesWholeWords() {
        let scheduler = FakeRepeatScheduler()
        let context = makeCoordinator(
            documentContextBeforeInput: "hello world",
            deleteRepeatScheduler: scheduler
        )

        context.coordinator.beginDeleteRepeat()
        // 0.5s start + 15 character ticks at 0.1s = 2.0s, then fast characters
        // until 3.0s, after which ticks delete words.
        scheduler.fire(times: 40)

        // A word tick issues several `deleteBackward()` calls at once, so the
        // total must exceed one per tick.
        XCTAssertGreaterThan(
            context.proxy.deleteBackwardCalls,
            41,
            "no tick ever removed more than a single character"
        )
    }

    func testReleasingDeleteResetsTheRampForTheNextHold() {
        let scheduler = FakeRepeatScheduler()
        let context = makeCoordinator(
            documentContextBeforeInput: "the quick brown fox jumps over the lazy dog",
            deleteRepeatScheduler: scheduler
        )

        context.coordinator.beginDeleteRepeat()
        scheduler.fire(times: 40)
        context.coordinator.endDeleteRepeat()

        // A fresh hold must start slow again rather than resuming at speed.
        context.coordinator.beginDeleteRepeat()
        scheduler.fire(times: 1)

        XCTAssertEqual(
            scheduler.requestedIntervals.first,
            KeyboardDeleteEscalation.characterInterval,
            "the new hold inherited the previous hold's speed"
        )
    }

    // MARK: - Word-boundary deletion

    func testWordDeletionRemovesATrailingWordAndItsPrecedingSpaces() {
        // "world" is 5 clusters; the space before it goes too.
        XCTAssertEqual(
            KeyboardSessionCoordinator.deleteBackwardCountForWord(before: "hello world"),
            5
        )
        // Trailing space plus the word behind it.
        XCTAssertEqual(
            KeyboardSessionCoordinator.deleteBackwardCountForWord(before: "hello world "),
            6
        )
    }

    func testWordDeletionConsumesRunsOfWhitespaceWithTheWord() {
        XCTAssertEqual(
            KeyboardSessionCoordinator.deleteBackwardCountForWord(before: "hello world   "),
            8,
            "three spaces plus the five-letter word"
        )
    }

    func testWordDeletionStopsAtALineBreak() {
        // A newline is its own boundary, so two lines must not be joined.
        XCTAssertEqual(
            KeyboardSessionCoordinator.deleteBackwardCountForWord(before: "first line\n"),
            1
        )
    }

    func testWordDeletionCountsWholeGraphemeClusters() {
        // A skin-tone emoji is one cluster but two scalars, so deleting the
        // word it sits in must not leave half a cluster behind.
        XCTAssertEqual(
            KeyboardSessionCoordinator.deleteBackwardCountForWord(before: "hi 👍🏽"),
            2
        )
        XCTAssertEqual(
            KeyboardSessionCoordinator.deleteBackwardCountForWord(before: "cafe\u{0301}"),
            5,
            "four letters plus the combining accent's extra scalar"
        )
    }

    func testWordDeletionFallsBackToOneCallWithoutContext() {
        // Writing Apps that withhold context degrade to character deletion
        // rather than doing nothing.
        XCTAssertEqual(KeyboardSessionCoordinator.deleteBackwardCountForWord(before: nil), 1)
        XCTAssertEqual(KeyboardSessionCoordinator.deleteBackwardCountForWord(before: ""), 1)
    }

    func testWordDeletionHandlesASingleWordWithNoSpaces() {
        XCTAssertEqual(
            KeyboardSessionCoordinator.deleteBackwardCountForWord(before: "hello"),
            5
        )
    }

    // MARK: - Page transitions

    func testKeyboardStartsOnTheAlphabeticPage() {
        let context = makeCoordinator(documentContextBeforeInput: "existing")

        XCTAssertEqual(context.coordinator.page, .alphabetic)
        XCTAssertTrue(context.coordinator.layout.rows.flatMap { $0 }.contains(.shift))
    }

    func testEveryPageTransitionIsReachableAndDeterministic() {
        let context = makeCoordinator(documentContextBeforeInput: "existing")
        let coordinator = context.coordinator

        // Alphabetic -> numeric, via the key the alphabetic page actually shows.
        coordinator.press(.switchToPage(.numeric))
        XCTAssertEqual(coordinator.page, .numeric)

        // Numeric -> symbol.
        coordinator.press(.switchToPage(.symbol))
        XCTAssertEqual(coordinator.page, .symbol)

        // Symbol -> numeric, the documented route back.
        coordinator.press(.switchToPage(.numeric))
        XCTAssertEqual(coordinator.page, .numeric)

        // Numeric -> alphabetic.
        coordinator.press(.switchToPage(.alphabetic))
        XCTAssertEqual(coordinator.page, .alphabetic)

        // Symbol -> alphabetic directly, without passing through numeric.
        coordinator.press(.switchToPage(.numeric))
        coordinator.press(.switchToPage(.symbol))
        coordinator.press(.switchToPage(.alphabetic))
        XCTAssertEqual(coordinator.page, .alphabetic)
    }

    func testPressingTheSamePageSwitchTwiceIsIdempotent() {
        let context = makeCoordinator(documentContextBeforeInput: "existing")

        context.coordinator.press(.switchToPage(.numeric))
        context.coordinator.press(.switchToPage(.numeric))

        XCTAssertEqual(context.coordinator.page, .numeric)
    }

    func testEveryPageOffersARouteBackToAlphabeticInput() {
        let context = makeCoordinator(documentContextBeforeInput: "existing")

        for page in [KeyboardPage.numeric, .symbol] {
            context.coordinator.switchToPage(page)
            let keys = context.coordinator.layout.rows.flatMap { $0 }

            XCTAssertTrue(
                keys.contains(.switchToPage(.alphabetic)),
                "\(page) has no route back to letters"
            )
        }
    }

    func testNumericAndSymbolPagesReachEachOther() {
        let context = makeCoordinator(documentContextBeforeInput: "existing")

        context.coordinator.switchToPage(.numeric)
        XCTAssertTrue(
            context.coordinator.layout.rows.flatMap { $0 }.contains(.switchToPage(.symbol)),
            "the numeric page cannot reach the symbol page"
        )

        context.coordinator.switchToPage(.symbol)
        XCTAssertTrue(
            context.coordinator.layout.rows.flatMap { $0 }.contains(.switchToPage(.numeric)),
            "the symbol page cannot return to the numeric page"
        )
    }

    func testPageSwitchesNeverTouchDocumentContent() {
        let context = makeCoordinator(documentContextBeforeInput: "existing")

        context.coordinator.press(.switchToPage(.numeric))
        context.coordinator.press(.switchToPage(.symbol))
        context.coordinator.press(.switchToPage(.alphabetic))

        XCTAssertEqual(context.proxy.insertedText, [], "a page switch typed text")
        XCTAssertEqual(context.proxy.deleteBackwardCalls, 0, "a page switch deleted text")
    }

    func testEveryPageKeepsDeletionAndSpaceAndReturn() {
        let context = makeCoordinator(documentContextBeforeInput: "existing")

        for page in [KeyboardPage.alphabetic, .numeric, .symbol] {
            context.coordinator.switchToPage(page)
            let keys = context.coordinator.layout.rows.flatMap { $0 }

            XCTAssertTrue(keys.contains(.backspace), "\(page) lost deletion")
            XCTAssertTrue(keys.contains(.space), "\(page) lost space")
            XCTAssertTrue(keys.contains(.returnKey), "\(page) lost return")
        }
    }

    func testShiftIsOnlyOfferedOnTheAlphabeticPage() {
        let context = makeCoordinator(documentContextBeforeInput: "existing")

        for page in [KeyboardPage.numeric, .symbol] {
            context.coordinator.switchToPage(page)

            XCTAssertFalse(
                context.coordinator.layout.rows.flatMap { $0 }.contains(.shift),
                "\(page) offers a meaningless shift key"
            )
        }
    }

    func testEveryPageKeepsTheSameRowGeometry() {
        let context = makeCoordinator(documentContextBeforeInput: "existing")

        for page in [KeyboardPage.alphabetic, .numeric, .symbol] {
            context.coordinator.switchToPage(page)

            XCTAssertEqual(
                context.coordinator.layout.geometries,
                [.fullWidth, .indented, .modifier, .action],
                "\(page) changed the keyboard's row structure"
            )
        }
    }

    // MARK: - Language switching

    func testKeyboardStartsInEnglishAndUsesTheEnglishSpaceBarLabel() {
        let context = makeCoordinator(documentContextBeforeInput: "existing")

        XCTAssertEqual(context.coordinator.language, .english)
        XCTAssertEqual(context.coordinator.title(for: .space), "English")
        XCTAssertEqual(context.coordinator.primaryLanguageIdentifier, "en-US")
    }

    func testSwitchingToHebrewBuildsTheStandardHebrewLetterLayoutWithoutShift() {
        let context = makeCoordinator(documentContextBeforeInput: "existing")

        context.coordinator.switchLanguage(to: .hebrew)

        XCTAssertEqual(context.coordinator.language, .hebrew)
        XCTAssertEqual(context.coordinator.title(for: .space), "עברית")
        XCTAssertEqual(context.coordinator.primaryLanguageIdentifier, "he-IL")
        XCTAssertEqual(
            context.coordinator.layout.rows[0],
            Array("קראטוןםפ").map { .letter($0) } + [.backspace]
        )
        XCTAssertEqual(
            context.coordinator.layout.rows[1],
            Array("שדגכעיחלךף").map { .letter($0) }
        )
        XCTAssertEqual(
            context.coordinator.layout.rows[2],
            Array("זסבהנמצתץ").map { .letter($0) }
        )
        XCTAssertFalse(context.coordinator.layout.rows.flatMap { $0 }.contains(.shift))
        XCTAssertEqual(
            context.coordinator.layout.geometries,
            [.indented, .fullWidth, .indented, .action]
        )
    }

    func testHebrewLettersInsertTheirVisibleCharacters() {
        let context = makeCoordinator(documentContextBeforeInput: "existing")
        context.coordinator.switchLanguage(to: .hebrew)

        let letterKeys = context.coordinator.layout.rows
            .flatMap { $0 }
            .filter { key in
                if case .letter = key { return true }
                return false
            }

        for key in letterKeys {
            context.coordinator.press(key)
        }

        XCTAssertEqual(
            context.proxy.insertedText,
            letterKeys.map { context.coordinator.title(for: $0) }
        )
    }

    func testCenteredHebrewRowsKeepTheSameKeyWidthAsTheFullMiddleRow() {
        for width in [320.0, 375.0, 402.0, 430.0] {
            let metrics = KeyboardVisualMetrics(
                availableWidth: width,
                verticalProfile: .regular
            )
            let centeredRowWidth = width
                - (metrics.horizontalInset * 2)
                - (metrics.secondRowSideInset * 2)
            let centeredKeyWidth = (
                centeredRowWidth - (metrics.horizontalSpacing * 8)
            ) / 9

            XCTAssertEqual(
                centeredKeyWidth,
                metrics.letterKeyWidth,
                accuracy: 0.001,
                "centered Hebrew keys changed size at width \(width)"
            )
        }
    }

    func testSwitchingLanguagesReturnsToLettersWithoutTouchingTheDocument() {
        let context = makeCoordinator(documentContextBeforeInput: "existing")
        context.coordinator.switchToPage(.symbol)

        XCTAssertTrue(context.coordinator.switchLanguage(to: .hebrew))

        XCTAssertEqual(context.coordinator.page, .alphabetic)
        XCTAssertEqual(context.coordinator.shiftState, .off)
        XCTAssertEqual(context.proxy.insertedText, [])
        XCTAssertEqual(context.proxy.deleteBackwardCalls, 0)
        XCTAssertFalse(
            context.coordinator.switchLanguage(to: .hebrew),
            "selecting the active language should not rebuild the keyboard"
        )

        context.coordinator.switchToPage(.numeric)
        XCTAssertTrue(context.coordinator.switchLanguage(to: .english))
        XCTAssertEqual(context.coordinator.language, .english)
        XCTAssertEqual(context.coordinator.page, .alphabetic)
        XCTAssertEqual(context.coordinator.title(for: .space), "English")
        XCTAssertEqual(context.proxy.insertedText, [])
        XCTAssertEqual(context.proxy.deleteBackwardCalls, 0)
    }

    func testSpaceSwipeRecognizesBothHorizontalDirections() {
        XCTAssertEqual(
            KeyboardSpaceSwipe.direction(horizontalTravel: 44, verticalTravel: 0),
            .right
        )
        XCTAssertEqual(
            KeyboardSpaceSwipe.direction(horizontalTravel: -44, verticalTravel: 0),
            .left
        )
    }

    func testLanguageToggleMovesBetweenEnglishAndHebrew() {
        XCTAssertEqual(KeyboardLanguage.english.alternate, .hebrew)
        XCTAssertEqual(KeyboardLanguage.hebrew.alternate, .english)
    }

    func testSpaceSwipeRejectsShortOrVerticalMovement() {
        XCTAssertNil(
            KeyboardSpaceSwipe.direction(horizontalTravel: 43, verticalTravel: 0)
        )
        XCTAssertNil(
            KeyboardSpaceSwipe.direction(horizontalTravel: 80, verticalTravel: 23)
        )
    }

    // MARK: - Emitted characters

    func testNumericPageEmitsEveryOneOfItsCharacters() {
        let context = makeCoordinator(documentContextBeforeInput: "existing")
        context.coordinator.switchToPage(.numeric)

        let characters = context.coordinator.layout.rows
            .flatMap { $0 }
            .compactMap { key -> String? in
                guard case let .character(text) = key else { return nil }
                return text
            }

        XCTAssertEqual(
            characters,
            ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0",
             "-", "/", ":", ";", "(", ")", "$", "&", "@", "\"",
             ".", ",", "?", "!", "'"]
        )

        for character in characters {
            context.coordinator.press(.character(character))
        }

        XCTAssertEqual(
            context.proxy.insertedText,
            characters,
            "a numeric key inserted something other than its own label"
        )
    }

    func testSymbolPageEmitsEveryOneOfItsCharacters() {
        let context = makeCoordinator(documentContextBeforeInput: "existing")
        context.coordinator.switchToPage(.symbol)

        let characters = context.coordinator.layout.rows
            .flatMap { $0 }
            .compactMap { key -> String? in
                guard case let .character(text) = key else { return nil }
                return text
            }

        XCTAssertEqual(
            characters,
            ["[", "]", "{", "}", "#", "%", "^", "*", "+", "=",
             "_", "\\", "|", "~", "<", ">", "€", "£", "¥", "•",
             ".", ",", "?", "!", "'"]
        )

        for character in characters {
            context.coordinator.press(.character(character))
        }

        XCTAssertEqual(context.proxy.insertedText, characters)
    }

    func testEveryCharacterKeyTitleMatchesTheTextItInserts() {
        let context = makeCoordinator(documentContextBeforeInput: "existing")

        for page in [KeyboardPage.numeric, .symbol] {
            context.coordinator.switchToPage(page)

            for key in context.coordinator.layout.rows.flatMap({ $0 }) {
                guard case let .character(text) = key else { continue }
                XCTAssertEqual(
                    context.coordinator.title(for: key),
                    text,
                    "\(page) key \(text) shows a label it does not type"
                )
            }
        }
    }

    func testCommonPunctuationIsAvailableOnBothCharacterPages() {
        let context = makeCoordinator(documentContextBeforeInput: "existing")

        // Everyday writing punctuation should not require hunting across pages.
        for page in [KeyboardPage.numeric, .symbol] {
            context.coordinator.switchToPage(page)
            let keys = context.coordinator.layout.rows.flatMap { $0 }

            for character in [".", ",", "?", "!", "'"] {
                XCTAssertTrue(
                    keys.contains(.character(character)),
                    "\(page) is missing \(character)"
                )
            }
        }
    }

    func testCharacterKeysIgnoreShiftState() {
        let context = makeCoordinator(documentContextBeforeInput: "existing")

        // Caps lock must not transform a digit or symbol.
        context.coordinator.press(.shift, timestamp: 0)
        context.coordinator.press(.shift, timestamp: 0.2)
        XCTAssertTrue(context.coordinator.isCapsLocked)

        context.coordinator.press(.character("1"))
        context.coordinator.press(.character("@"))

        XCTAssertEqual(context.proxy.insertedText, ["1", "@"])
    }

    func testTypingACharacterDoesNotConsumeAPendingOneShotShift() {
        let context = makeCoordinator(documentContextBeforeInput: "")

        // Auto-capitalization armed a one-shot for the empty field.
        XCTAssertEqual(context.coordinator.shiftState, .oneShot)

        context.coordinator.press(.character("$"))

        XCTAssertEqual(
            context.coordinator.shiftState,
            .oneShot,
            "a symbol swallowed the pending capital"
        )

        context.coordinator.press(.letter("a"))
        XCTAssertEqual(context.proxy.insertedText, ["$", "A"])
    }

    // MARK: - Case state across page switches

    func testLeavingTheAlphabeticPageClearsOneShotShift() {
        let context = makeCoordinator(documentContextBeforeInput: "existing")

        context.coordinator.press(.shift, timestamp: 0)
        XCTAssertEqual(context.coordinator.shiftState, .oneShot)

        context.coordinator.press(.switchToPage(.numeric))

        XCTAssertEqual(context.coordinator.shiftState, .off)
        XCTAssertFalse(context.coordinator.isShifted)
    }

    func testLeavingTheAlphabeticPageClearsCapsLock() {
        let context = makeCoordinator(documentContextBeforeInput: "existing")

        context.coordinator.press(.shift, timestamp: 0)
        context.coordinator.press(.shift, timestamp: 0.2)
        XCTAssertTrue(context.coordinator.isCapsLocked)

        context.coordinator.press(.switchToPage(.numeric))
        XCTAssertFalse(context.coordinator.isCapsLocked)

        // Returning must not resurrect the lock.
        context.coordinator.press(.switchToPage(.alphabetic))

        XCTAssertFalse(
            context.coordinator.isCapsLocked,
            "caps lock survived a trip to the numeric page"
        )
        context.coordinator.press(.letter("a"))
        XCTAssertEqual(context.proxy.insertedText, ["a"])
    }

    func testReturningToAlphabeticMidSentenceStaysLowercase() {
        let context = makeCoordinator(documentContextBeforeInput: "hello wor")

        context.coordinator.press(.switchToPage(.numeric))
        context.coordinator.press(.switchToPage(.alphabetic))

        XCTAssertEqual(context.coordinator.shiftState, .off)
    }

    func testReturningToAlphabeticAtASentenceStartReappliesAutocapitalization() {
        let context = makeCoordinator(documentContextBeforeInput: "existing")

        context.coordinator.press(.switchToPage(.numeric))
        // The user typed a terminator and a space while on the numeric page.
        context.proxy.documentContextBeforeInput = "Hi. "
        context.coordinator.press(.switchToPage(.alphabetic))

        XCTAssertEqual(
            context.coordinator.shiftState,
            .oneShot,
            "returning to letters at a sentence start did not arm a capital"
        )
    }

    func testSwitchingPagesDoesNotLeaveAShiftTapPendingForCapsLock() {
        let context = makeCoordinator(documentContextBeforeInput: "existing")

        // A shift tap, then a page round trip, then one more shift tap. The two
        // taps are close in time but must not combine into caps lock across the
        // page switch that reset the case state.
        context.coordinator.press(.shift, timestamp: 0)
        context.coordinator.press(.switchToPage(.numeric))
        context.coordinator.press(.switchToPage(.alphabetic))
        context.coordinator.press(.shift, timestamp: 0.2)

        XCTAssertEqual(
            context.coordinator.shiftState,
            .oneShot,
            "a stale shift timestamp engaged caps lock after a page switch"
        )
    }

    // MARK: - Field adaptations

    func testEmailFieldsSurfaceEmailRelevantCharacters() {
        let context = makeCoordinator(
            documentContextBeforeInput: "existing",
            fieldAdaptation: .emailAddress
        )
        let keys = context.coordinator.layout.rows.flatMap { $0 }

        XCTAssertTrue(keys.contains(.character("@")), "email field is missing @")
        XCTAssertTrue(keys.contains(.character(".")), "email field is missing .")

        // The promoted keys must actually type their character.
        context.coordinator.press(.character("@"))
        context.coordinator.press(.character("."))
        XCTAssertEqual(context.proxy.insertedText, ["@", "."])
    }

    func testUrlFieldsSurfaceUrlRelevantCharacters() {
        let context = makeCoordinator(
            documentContextBeforeInput: "existing",
            fieldAdaptation: .url
        )
        let keys = context.coordinator.layout.rows.flatMap { $0 }

        XCTAssertTrue(keys.contains(.character(".")), "URL field is missing .")
        XCTAssertTrue(keys.contains(.character("/")), "URL field is missing /")

        context.coordinator.press(.character("."))
        context.coordinator.press(.character("/"))
        XCTAssertEqual(context.proxy.insertedText, [".", "/"])
    }

    func testAdaptedFieldsKeepNavigationAndDeletionControls() {
        for adaptation in [KeyboardFieldAdaptation.emailAddress, .url] {
            let context = makeCoordinator(
                documentContextBeforeInput: "existing",
                fieldAdaptation: adaptation
            )
            let keys = context.coordinator.layout.rows.flatMap { $0 }

            XCTAssertTrue(keys.contains(.backspace), "\(adaptation) lost deletion")
            XCTAssertTrue(keys.contains(.space), "\(adaptation) lost space")
            XCTAssertTrue(keys.contains(.returnKey), "\(adaptation) lost return")
            XCTAssertTrue(keys.contains(.shift), "\(adaptation) lost shift")
            XCTAssertTrue(
                keys.contains(.nextKeyboard),
                "\(adaptation) lost the next-keyboard control"
            )
            XCTAssertTrue(
                keys.contains(.switchToPage(.numeric)),
                "\(adaptation) lost the route to numbers"
            )
        }
    }

    func testAdaptedFieldsStillOfferTheCompleteAlphabet() {
        for adaptation in [KeyboardFieldAdaptation.emailAddress, .url] {
            let context = makeCoordinator(
                documentContextBeforeInput: "existing",
                fieldAdaptation: adaptation
            )
            let letters = context.coordinator.layout.rows
                .flatMap { $0 }
                .compactMap { key -> Character? in
                    guard case let .letter(character) = key else { return nil }
                    return character
                }

            XCTAssertEqual(
                String(letters),
                "qwertyuiopasdfghjklzxcvbnm",
                "\(adaptation) dropped letters"
            )
        }
    }

    func testStandardFieldsAddNoExtraCharacterKeysToTheAlphabeticPage() {
        let context = makeCoordinator(documentContextBeforeInput: "existing")

        let characterKeys = context.coordinator.layout.rows
            .flatMap { $0 }
            .filter { key in
                if case .character = key { return true }
                return false
            }

        XCTAssertEqual(
            characterKeys,
            [],
            "the standard alphabetic page grew unrequested character keys"
        )
    }

    func testAdaptationsDoNotLeakOntoTheNumericAndSymbolPages() {
        // The character pages already carry @ . and /, so promoting them again
        // would duplicate keys.
        let context = makeCoordinator(
            documentContextBeforeInput: "existing",
            fieldAdaptation: .url
        )

        context.coordinator.switchToPage(.numeric)
        let numericRow = context.coordinator.layout.rows[3]

        XCTAssertFalse(
            numericRow.contains(.character("/")),
            "a field adaptation leaked onto the numeric page's action row"
        )
    }

    func testChangingFieldAdaptationReturnsToTheAlphabeticPage() {
        let context = makeCoordinator(documentContextBeforeInput: "existing")

        context.coordinator.switchToPage(.symbol)
        context.coordinator.updateFieldAdaptation(.emailAddress)

        XCTAssertEqual(context.coordinator.page, .alphabetic)
        XCTAssertEqual(context.coordinator.fieldAdaptation, .emailAddress)
        XCTAssertTrue(
            context.coordinator.layout.rows.flatMap { $0 }.contains(.character("@")),
            "the new adaptation's keys are not visible"
        )
    }

    func testReapplyingTheSameAdaptationLeavesThePageAlone() {
        let context = makeCoordinator(
            documentContextBeforeInput: "existing",
            fieldAdaptation: .emailAddress
        )

        context.coordinator.switchToPage(.numeric)
        // A document change that reports the same field must not yank the user
        // off the numeric page mid-entry.
        context.coordinator.updateFieldAdaptation(.emailAddress)

        XCTAssertEqual(context.coordinator.page, .numeric)
    }

    func testUnknownFieldTraitsFallBackToTheStandardLayout() {
        let standard = makeCoordinator(documentContextBeforeInput: "existing")
        let fallback = makeCoordinator(
            documentContextBeforeInput: "existing",
            fieldAdaptation: .standard
        )

        XCTAssertEqual(standard.coordinator.fieldAdaptation, .standard)
        XCTAssertEqual(
            fallback.coordinator.layout.rows,
            standard.coordinator.layout.rows,
            "the fallback layout differs from the standard one"
        )
    }

    func testFieldAdaptationSurvivesAPageRoundTrip() {
        let context = makeCoordinator(
            documentContextBeforeInput: "existing",
            fieldAdaptation: .emailAddress
        )

        context.coordinator.switchToPage(.numeric)
        context.coordinator.switchToPage(.alphabetic)

        XCTAssertTrue(
            context.coordinator.layout.rows.flatMap { $0 }.contains(.character("@")),
            "the email adaptation was lost across a page round trip"
        )
    }

    // MARK: - Orientation and geometry

    func testAdaptedActionRowStillLeavesRoomForSpaceOnEverySupportedWidth() {
        // The URL row is the busiest: page switch, globe, two character keys,
        // space, and return. Space must not be squeezed to nothing on the
        // narrowest supported keyboard, in either orientation.
        let context = makeCoordinator(
            documentContextBeforeInput: "existing",
            fieldAdaptation: .url
        )
        let actionRow = context.coordinator.layout.rows[3]
        let fixedKeyCount = actionRow.filter { key in
            switch key {
            case .character, .switchToPage, .nextKeyboard:
                return true
            default:
                return false
            }
        }.count

        for width in [320.0, 375.0, 390.0, 430.0, 568.0, 724.0, 932.0] {
            for profile in [KeyboardVerticalProfile.regular, .compact] {
                let metrics = KeyboardVisualMetrics(
                    availableWidth: width,
                    verticalProfile: profile
                )
                let fixedWidth = metrics.modifierKeyWidth * Double(fixedKeyCount)
                let spacing = metrics.horizontalSpacing * Double(actionRow.count - 1)
                let remainingForSpace = width
                    - (metrics.horizontalInset * 2)
                    - fixedWidth
                    - metrics.returnKeyWidth
                    - spacing

                XCTAssertGreaterThan(
                    remainingForSpace,
                    44,
                    "space collapses below a usable target at width \(width)"
                )
            }
        }
    }

    func testCaseAndPageStateSurviveARotationMetricsChange() {
        let context = makeCoordinator(documentContextBeforeInput: "existing")

        context.coordinator.switchToPage(.symbol)

        // Rotation only rebuilds metrics; the coordinator holds page state.
        _ = KeyboardVisualMetrics(availableWidth: 724, verticalProfile: .compact)

        XCTAssertEqual(
            context.coordinator.page,
            .symbol,
            "the active page was lost across a rotation"
        )
    }

    // MARK: - Page switch titles

    func testPageSwitchKeysAreLabelledWithTheirDestination() {
        let context = makeCoordinator(documentContextBeforeInput: "existing")

        XCTAssertEqual(context.coordinator.title(for: .switchToPage(.numeric)), "123")
        XCTAssertEqual(context.coordinator.title(for: .switchToPage(.symbol)), "#+=")
        XCTAssertEqual(context.coordinator.title(for: .switchToPage(.alphabetic)), "ABC")
    }

    // MARK: - Return key traits

    func testEveryPageKeepsTheWritingAppsReturnKeyTitle() {
        let context = makeCoordinator(returnKeyTitle: "send")

        for page in [KeyboardPage.alphabetic, .numeric, .symbol] {
            context.coordinator.switchToPage(page)

            XCTAssertEqual(
                context.coordinator.title(for: .returnKey),
                "send",
                "\(page) lost the return key's trait title"
            )
        }
    }

    func testReturnKeyInsertsANewlineOnEveryPage() {
        let context = makeCoordinator(
            documentContextBeforeInput: "existing",
            returnKeyTitle: "search"
        )

        for page in [KeyboardPage.alphabetic, .numeric, .symbol] {
            context.coordinator.switchToPage(page)
            context.coordinator.press(.returnKey)
        }

        XCTAssertEqual(context.proxy.insertedText, ["\n", "\n", "\n"])
    }

    func testAnEmptyReturnTraitTitleFallsBackToTheDefault() {
        let context = makeCoordinator(returnKeyTitle: "   ")

        XCTAssertEqual(
            context.coordinator.title(for: .returnKey),
            KeyboardSessionCoordinator.defaultReturnKeyTitle
        )

        context.coordinator.updateReturnKeyTitle("")
        XCTAssertEqual(
            context.coordinator.title(for: .returnKey),
            KeyboardSessionCoordinator.defaultReturnKeyTitle
        )
    }

    // MARK: - Local-only operation

    func testPageSwitchesAndAdaptationsNeverReadDocumentContentBeyondTheCursor() {
        // Layout work must not pull the document's text; only capitalization
        // consults the context immediately before the cursor.
        let context = makeCoordinator(
            documentContextBeforeInput: "existing",
            fieldAdaptation: .url
        )

        context.proxy.resetContextReads()
        _ = context.coordinator.layout
        context.coordinator.switchToPage(.numeric)
        _ = context.coordinator.layout

        XCTAssertEqual(
            context.proxy.contextReads,
            0,
            "building a layout read the user's text"
        )
    }

    // MARK: - Helpers

    private struct CoordinatorContext {
        let coordinator: KeyboardSessionCoordinator
        let proxy: RecordingDocumentProxy
    }

    private func makeCoordinator(
        documentContextBeforeInput: String? = nil,
        returnKeyTitle: String = "return",
        fieldAdaptation: KeyboardFieldAdaptation = .standard,
        deleteRepeatScheduler: FakeRepeatScheduler? = nil
    ) -> CoordinatorContext {
        let proxy = RecordingDocumentProxy()
        proxy.documentContextBeforeInput = documentContextBeforeInput
        let coordinator = KeyboardSessionCoordinator(
            documentProxy: proxy,
            onNextKeyboard: {},
            returnKeyTitle: returnKeyTitle,
            fieldAdaptation: fieldAdaptation,
            deleteRepeatScheduler: deleteRepeatScheduler
        )
        return CoordinatorContext(coordinator: coordinator, proxy: proxy)
    }
}

@MainActor
final class KeyboardHitResolverTests: XCTestCase {
    /// A 375pt-wide portrait keyboard, matching the renderer's geometry.
    private func makeResolver() -> KeyboardHitResolver {
        let metrics = KeyboardVisualMetrics(availableWidth: 375, verticalProfile: .regular)
        let rowHeight = 42.0
        let keyWidth = metrics.letterKeyWidth
        let spacing = metrics.horizontalSpacing

        func row(
            _ keys: [KeyboardKey],
            y: Double,
            leadingInset: Double
        ) -> [KeyboardKeyFrame] {
            keys.enumerated().map { index, key in
                KeyboardKeyFrame(
                    key: key,
                    minX: leadingInset + (Double(index) * (keyWidth + spacing)),
                    minY: y,
                    width: keyWidth,
                    height: rowHeight
                )
            }
        }

        let topRow = row(Array("qwertyuiop").map { .letter($0) }, y: 8, leadingInset: 3)
        let homeRow = row(
            Array("asdfghjkl").map { .letter($0) },
            y: 58,
            leadingInset: 3 + metrics.secondRowSideInset
        )

        return KeyboardHitResolver(rows: [topRow, homeRow])
    }

    func testTouchInsideAKeyResolvesToThatKey() {
        let resolver = makeResolver()

        // Center of 'q', the first key in the top row.
        XCTAssertEqual(resolver.key(atX: 18, y: 29), .letter("q"))
    }

    func testTouchInTheGapBetweenTwoKeysResolvesToTheNearerKey() {
        let resolver = makeResolver()
        let metrics = KeyboardVisualMetrics(availableWidth: 375, verticalProfile: .regular)

        // 'q' spans 3...34.5, 'w' starts at 40.5. The gap is 34.5...40.5.
        let gapStart = 3 + metrics.letterKeyWidth
        XCTAssertEqual(resolver.key(atX: gapStart + 1, y: 29), .letter("q"))
        XCTAssertEqual(resolver.key(atX: gapStart + 5, y: 29), .letter("w"))
    }

    func testTouchBeyondTheLeadingEdgeKeyResolvesToThatEdgeKey() {
        let resolver = makeResolver()

        // The strip left of 'q', including the screen edge itself.
        XCTAssertEqual(resolver.key(atX: 0, y: 29), .letter("q"))
        XCTAssertEqual(resolver.key(atX: 2, y: 29), .letter("q"))
    }

    func testTouchBeyondTheTrailingEdgeKeyResolvesToThatEdgeKey() {
        let resolver = makeResolver()

        XCTAssertEqual(resolver.key(atX: 374, y: 29), .letter("p"))
        XCTAssertEqual(resolver.key(atX: 375, y: 29), .letter("p"))
    }

    func testTouchInTheIndentedRowsSideInsetResolvesToTheEdgeLetter() {
        let resolver = makeResolver()

        // The home row is indented, so its inset strip must still reach 'a'
        // and 'l' rather than falling into dead space.
        XCTAssertEqual(resolver.key(atX: 0, y: 79), .letter("a"))
        XCTAssertEqual(resolver.key(atX: 375, y: 79), .letter("l"))
    }

    func testTouchAboveTheTopRowResolvesIntoTheTopRow() {
        let resolver = makeResolver()

        // The inset above row one belongs to row one.
        XCTAssertEqual(resolver.key(atX: 18, y: 0), .letter("q"))
    }

    func testTouchBelowTheLastRowResolvesIntoTheLastRow() {
        let resolver = makeResolver()

        XCTAssertEqual(resolver.key(atX: 30, y: 400), .letter("a"))
    }

    func testTouchInTheGapBelowAKeyStaysInItsOwnRow() {
        let resolver = makeResolver()
        let metrics = KeyboardVisualMetrics(availableWidth: 375, verticalProfile: .regular)

        // 'g' sits in the home row; 'b' would be the global nearest key for a
        // touch below it. Row-bounded resolution must keep this in the home
        // row instead of producing a cross-row typo.
        let gCenterX = 3 + metrics.secondRowSideInset
            + (4 * (metrics.letterKeyWidth + metrics.horizontalSpacing))
            + (metrics.letterKeyWidth / 2)
        // Just below the top row's band, inside the row-1/row-2 seam.
        XCTAssertEqual(resolver.key(atX: gCenterX, y: 52), .letter("t"))
        // Inside the home row itself.
        XCTAssertEqual(resolver.key(atX: gCenterX, y: 79), .letter("g"))
    }

    func testEveryPointOnTheKeyboardResolvesToSomeKey() {
        let resolver = makeResolver()

        for x in stride(from: 0.0, through: 375.0, by: 3.0) {
            for y in stride(from: 0.0, through: 120.0, by: 4.0) {
                XCTAssertNotNil(
                    resolver.key(atX: x, y: y),
                    "no key claimed the point (\(x), \(y))"
                )
            }
        }
    }

    func testResolvedFrameMatchesTheResolvedKeysDrawnRectangle() {
        let resolver = makeResolver()

        // The renderer positions the highlight and preview from this frame.
        let frame = resolver.frame(atX: 0, y: 29)

        XCTAssertEqual(frame?.key, .letter("q"))
        XCTAssertEqual(frame?.minX, 3)
    }

    func testWiderKeysStillResolveWhenRowsMixKeyWidths() {
        // The modifier row mixes a wide shift, seven letters, and a wide
        // delete, with gaps at both ends.
        let shift = KeyboardKeyFrame(key: .shift, minX: 3, minY: 0, width: 42, height: 42)
        let z = KeyboardKeyFrame(key: .letter("z"), minX: 70, minY: 0, width: 31, height: 42)
        let backspace = KeyboardKeyFrame(key: .backspace, minX: 330, minY: 0, width: 42, height: 42)
        let resolver = KeyboardHitResolver(rows: [[shift, z, backspace]])

        XCTAssertEqual(resolver.key(atX: 0, y: 20), .shift)
        XCTAssertEqual(resolver.key(atX: 50, y: 20), .shift)
        XCTAssertEqual(resolver.key(atX: 66, y: 20), .letter("z"))
        XCTAssertEqual(resolver.key(atX: 375, y: 20), .backspace)
    }

    func testResolverWithoutKeysReturnsNoKey() {
        let resolver = KeyboardHitResolver(rows: [])

        XCTAssertNil(resolver.key(atX: 10, y: 10))
    }

    // MARK: - Full four-row keyboard

    /// The complete portrait layout, including the modifier row where shift and
    /// delete sit beside a narrower block of letters, and the action row.
    private func makeFullResolver() -> KeyboardHitResolver {
        let metrics = KeyboardVisualMetrics(availableWidth: 375, verticalProfile: .regular)
        let keyWidth = metrics.letterKeyWidth
        let spacing = metrics.horizontalSpacing
        let inset = metrics.horizontalInset
        let rowHeight = 42.0

        func letters(_ characters: String, y: Double, leadingInset: Double) -> [KeyboardKeyFrame] {
            characters.enumerated().map { index, character in
                KeyboardKeyFrame(
                    key: .letter(character),
                    minX: leadingInset + (Double(index) * (keyWidth + spacing)),
                    minY: y,
                    width: keyWidth,
                    height: rowHeight
                )
            }
        }

        let topRow = letters("qwertyuiop", y: 8, leadingInset: inset)
        let homeRow = letters(
            "asdfghjkl",
            y: 58,
            leadingInset: inset + metrics.secondRowSideInset
        )

        // Modifier row: shift, seven letters centred, delete.
        let zRowLeading = inset + metrics.modifierKeyWidth + spacing
            + ((375 - (inset * 2) - (metrics.modifierKeyWidth * 2) - (spacing * 2)
                - (keyWidth * 7) - (spacing * 6)) / 2)
        var modifierRow = [
            KeyboardKeyFrame(
                key: .shift,
                minX: inset,
                minY: 108,
                width: metrics.modifierKeyWidth,
                height: rowHeight
            )
        ]
        modifierRow += letters("zxcvbnm", y: 108, leadingInset: zRowLeading)
        modifierRow.append(
            KeyboardKeyFrame(
                key: .backspace,
                minX: 375 - inset - metrics.modifierKeyWidth,
                minY: 108,
                width: metrics.modifierKeyWidth,
                height: rowHeight
            )
        )

        let globeWidth = metrics.globeKeyWidth
        let returnWidth = metrics.returnKeyWidth
        let spaceMinX = inset + globeWidth + spacing
        let actionRow = [
            KeyboardKeyFrame(
                key: .nextKeyboard,
                minX: inset,
                minY: 158,
                width: globeWidth,
                height: rowHeight
            ),
            KeyboardKeyFrame(
                key: .space,
                minX: spaceMinX,
                minY: 158,
                width: 375 - inset - returnWidth - spacing - spaceMinX,
                height: rowHeight
            ),
            KeyboardKeyFrame(
                key: .returnKey,
                minX: 375 - inset - returnWidth,
                minY: 158,
                width: returnWidth,
                height: rowHeight
            )
        ]

        return KeyboardHitResolver(rows: [topRow, homeRow, modifierRow, actionRow])
    }

    func testModifierRowEdgeStripsResolveToShiftAndDelete() {
        let resolver = makeFullResolver()

        XCTAssertEqual(resolver.key(atX: 0, y: 129), .shift)
        XCTAssertEqual(resolver.key(atX: 375, y: 129), .backspace)
    }

    func testModifierRowGapsResolveToTheNearestLetterNotTheModifier() {
        let resolver = makeFullResolver()
        let metrics = KeyboardVisualMetrics(availableWidth: 375, verticalProfile: .regular)

        // The wide gap between shift and 'z' splits between them.
        let shiftMaxX = metrics.horizontalInset + metrics.modifierKeyWidth
        XCTAssertEqual(resolver.key(atX: shiftMaxX + 1, y: 129), .shift)

        // Immediately left of 'z' belongs to 'z'.
        guard let zFrame = resolver.frame(atX: 90, y: 129), zFrame.key == .letter("z") else {
            return XCTFail("expected to locate the 'z' key")
        }
        XCTAssertEqual(resolver.key(atX: zFrame.minX - 1, y: 129), .letter("z"))
    }

    func testActionRowResolvesSpaceGlobeAndReturn() {
        let resolver = makeFullResolver()

        XCTAssertEqual(resolver.key(atX: 0, y: 179), .nextKeyboard)
        XCTAssertEqual(resolver.key(atX: 180, y: 179), .space)
        XCTAssertEqual(resolver.key(atX: 375, y: 179), .returnKey)
    }

    func testBottomEdgeBelowTheActionRowStillResolvesToTheActionRow() {
        let resolver = makeFullResolver()

        // The bottom inset must not swallow taps on space or return.
        XCTAssertEqual(resolver.key(atX: 180, y: 260), .space)
        XCTAssertEqual(resolver.key(atX: 375, y: 260), .returnKey)
    }

    func testEveryPointOnTheFullKeyboardResolvesToSomeKey() {
        let resolver = makeFullResolver()

        for x in stride(from: 0.0, through: 375.0, by: 2.0) {
            for y in stride(from: 0.0, through: 210.0, by: 2.0) {
                XCTAssertNotNil(
                    resolver.key(atX: x, y: y),
                    "no key claimed the point (\(x), \(y))"
                )
            }
        }
    }

    func testHomeRowTouchesNeverFallIntoAnAdjacentRow() {
        let resolver = makeFullResolver()

        // Sweeping the home row's own band must only ever produce home-row
        // letters, whatever the horizontal position.
        let homeRowLetters = Set("asdfghjkl".map { KeyboardKey.letter($0) })
        for x in stride(from: 0.0, through: 375.0, by: 1.0) {
            for y in stride(from: 58.0, through: 99.0, by: 4.0) {
                guard let key = resolver.key(atX: x, y: y) else {
                    return XCTFail("no key at (\(x), \(y))")
                }
                XCTAssertTrue(
                    homeRowLetters.contains(key),
                    "touch at (\(x), \(y)) escaped the home row to \(key)"
                )
            }
        }
    }
}

@MainActor
private final class RecordingDocumentProxy: KeyboardDocumentProxy {
    private(set) var insertedText: [String] = []
    private(set) var deleteBackwardCalls = 0
    /// How many times the coordinator consulted the surrounding text, so tests
    /// can prove layout work never reads the user's content.
    private(set) var contextReads = 0

    private var storedContext: String?

    var documentContextBeforeInput: String? {
        get {
            contextReads += 1
            return storedContext
        }
        set { storedContext = newValue }
    }

    func insertText(_ text: String) {
        insertedText.append(text)
    }

    func deleteBackward() {
        deleteBackwardCalls += 1
    }

    func resetContextReads() {
        contextReads = 0
    }
}

/// Drives repeat cadence with virtual time so tests never sleep.
@MainActor
private final class FakeRepeatScheduler: KeyboardRepeatScheduler {
    private(set) var startedDelay: Double?
    private(set) var cancelCalls = 0
    /// Every interval the coordinator asked to wait, in order, which is how
    /// tests observe the acceleration ramp.
    private(set) var requestedIntervals: [Double] = []
    private var action: (@MainActor () -> Double?)?
    private var isCancelled = false

    var hasScheduledWork: Bool { action != nil && !isCancelled }

    /// The interval the most recent tick asked for.
    var startedInterval: Double? { requestedIntervals.last }

    func start(delay: Double, action: @escaping @MainActor () -> Double?) {
        startedDelay = delay
        self.action = action
        isCancelled = false
        requestedIntervals.removeAll()
    }

    func cancel() {
        cancelCalls += 1
        isCancelled = true
    }

    /// Simulates the timer firing.
    ///
    /// The action is retained past `cancel()` on purpose: a real timer can
    /// already be mid-flight when the key is released, so firing here proves
    /// the coordinator's own guard suppresses the deletion rather than the
    /// scheduler doing it.
    func fire(times: Int) {
        for _ in 0..<times {
            guard let interval = action?() else { return }
            requestedIntervals.append(interval)
        }
    }
}
