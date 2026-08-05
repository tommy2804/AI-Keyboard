# Use OpenRouter With an On-Device Key for Personal Builds

Route Improvement Requests through OpenRouter using a credential stored in a gitignored source file, for development builds installed by Xcode onto the developer's own device. This knowingly departs from [ADR-0001](0001-use-firebase-ai-logic-for-private-beta.md) and from the spec's rule that no Gemini credential may sit on a device, in exchange for reaching a working Improve feature without standing up Firebase, App Check, and billing first.

The departure is safe only because the threat it ignores does not exist here: a credential in a distributed build is extractable from the binary by anyone holding it, whereas this build has exactly one user and one device. OpenRouter also buys model portability, which suits a phase where the right model is still an open question.

The cost is that this path cannot ship. Distributing to any other person — TestFlight, Private Beta, or App Store — requires moving the credential off the client, which is [ticket 20](../../.scratch/systemwide-ai-keyboard/issues/20-generate-real-suggestions-through-paid-gemini.md). ADR-0001 and [ADR-0004](0004-use-only-paid-gemini-processing.md) are therefore postponed rather than overturned, and this ADR is superseded the moment a build goes to someone else.
