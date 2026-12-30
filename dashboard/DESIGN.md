# Privacy Watch design language

The dashboard should answer three questions in order. What changed? Where was it found? What can I verify?

## Visual identity

The dark teal landscape comes from the app’s shield icon. A mint point sits on a ridge drawn in SwiftUI. It is an illustration and carries no measurement. Reserve the landscape for the overview. Use straight axes, paired bars and explicit day labels for actual measurements.

| Role | Color | Use |
| --- | --- | --- |
| Ink | #142F35 | Headlines and measured values |
| Slate | #53696F | Metadata, captions and explanatory text |
| Paper | #F5F8F8 | Workspace behind white panels |
| Teal | #006C5D | Actions, selected navigation and Sift series |
| Mint | #83F3CC | Detail on the dark teal landscape |
| Violet | #6555B5 | Glistening Summit and its chart series |
| Blue | #3262A5 | Fingerprinting checks |
| Amber | #A0510C | Findings or unavailable checks that deserve attention |

Use macOS system fonts and SF Symbols. Keep titles between 27 and 30 points, card results at 21, labels at 13 and metadata at 11–12. Use monospaced digits for changing counts and times. Give panels 16-point corners, a light border, 16–20 points of interior space and 14–16 points between neighbors.

## Behavior and language

- Put current scan state above measurements. Pause, failed scans and unavailable checks must be explicit. Never infer a clean device from an incomplete scan.
- Give each check a stable icon, name, text result and supporting count. A chevron means the entire card opens details. Preserve the selected check while moving between views.
- Use “installed” for code in the application archives, “cached” for retained files and “new” for previously unseen matching content. A match cannot establish execution, transmission or intent.
- Keep color redundant with words. Chart bars expose a daily breakdown on hover and through accessibility labels. Avoid unnecessary motion.
- Keep the primary action in the top right. Use the sidebar for monitoring controls. Confirm destructive actions and explain what remains.
- Copy only the selected scan’s summary on explicit request. Never include cached content, local paths or account information.

## Review before shipping

Check the default 1120 × 760 window and the 965 × 590 minimum. Test missing data, active monitoring, paused scans, populated and empty history, and long labels. Check that cache-only evidence stays visually distinct from a current installed match.
