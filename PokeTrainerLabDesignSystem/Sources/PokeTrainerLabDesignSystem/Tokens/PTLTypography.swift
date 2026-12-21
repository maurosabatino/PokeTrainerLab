import SwiftUI

/// Native system typography. Titles use semibold weight; numbers
/// use proportional styling unless a specific view needs tabular alignment.
///
/// Every token is a Dynamic Type text style, never a fixed point size,
/// so text scales through accessibility sizes.
public enum PTLTypography {
    public static let largeTitle = Font.system(.largeTitle).weight(.semibold)
    public static let title = Font.system(.title).weight(.semibold)
    public static let title2 = Font.system(.title2).weight(.semibold)
    public static let title3 = Font.system(.title3).weight(.semibold)
    public static let headline = Font.system(.headline).weight(.semibold)
    /// Large standalone numbers (percentages, counts, win rates).
    public static let metric = Font.system(.largeTitle).weight(.semibold)
    public static let metricSmall = Font.system(.title2).weight(.semibold)
    public static let body = Font.body
    public static let bodySemibold = Font.body.weight(.semibold)
    public static let subheadline = Font.subheadline
    public static let subheadlineSemibold = Font.subheadline.weight(.semibold)
    public static let caption = Font.caption
    public static let captionSemibold = Font.caption.weight(.semibold)
    /// Capsule badges and chips: text is always present, never color alone.
    public static let badge = Font.caption.weight(.semibold)
    public static let chip = Font.subheadline.weight(.semibold)
    public static let footnote = Font.footnote
    public static let footnoteSemibold = Font.footnote.weight(.semibold)
    /// Section kickers/overlines; pair with tracking at the call site.
    public static let overline = Font.caption2.weight(.semibold)
    /// Hero numbers larger than `metric` steps, still Dynamic Type.
    public static let metricLarge = Font.system(.largeTitle).weight(.semibold)
}
