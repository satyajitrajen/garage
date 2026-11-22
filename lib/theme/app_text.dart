/// Named type scale for the whole app. Every `fontSize:` in lib/ must use one
/// of these tokens. Face: Manrope (UI + display/headlines).
///
/// Values are design tokens for a ~390-wide phone. [AppScale] applies a
/// device + accessibility [TextScaler] so they resize per screen.
class AppText {
  AppText._();

  static const double micro = 9; // badges, overlines, flag chips
  static const double label = 11; // tile labels, list subtitles, small captions
  static const double caption = 12; // secondary body
  static const double body = 13; // primary body
  static const double subtitle = 14; // emphasized subtitles, stat values
  static const double title = 15; // section/card titles
  static const double headline = 18; // screen headlines, big figures
  static const double display = 22; // hero figures only
}
