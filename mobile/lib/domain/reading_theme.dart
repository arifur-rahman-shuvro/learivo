/// How the PDF reader shows pages. A colour matrix is applied over the page (4x5, as Flutter's
/// ColorFilter.matrix expects), so it works for any PDF.
enum ReadingTheme {
  normal('Normal', null),

  /// Warm paper: white becomes cream, so long reading is gentler.
  sepia('Sepia', <double>[
    0.96, 0, 0, 0, 0, //
    0, 0.91, 0, 0, 0,
    0, 0, 0.78, 0, 0,
    0, 0, 0, 1, 0,
  ]),

  /// Dark pages: colours are inverted and the hue turned back, so white pages go dark and a yellow
  /// highlight stays yellowish.
  night('Night', <double>[
    0.574, -1.430, -0.144, 0, 255, //
    -0.426, -0.430, -0.144, 0, 255,
    -0.426, -1.430, 0.856, 0, 255,
    0, 0, 0, 1, 0,
  ]);

  const ReadingTheme(this.label, this.matrix);
  final String label;
  final List<double>? matrix;

  static ReadingTheme parse(String? name) => ReadingTheme.values.firstWhere((t) => t.name == name, orElse: () => ReadingTheme.normal);

  /// What a colour (each channel 0 to 255) becomes. Used by tests and anywhere the maths is needed.
  (int, int, int) apply(int r, int g, int b) {
    final m = matrix;
    if (m == null) return (r, g, b);
    int ch(int row) => (m[row * 5] * r + m[row * 5 + 1] * g + m[row * 5 + 2] * b + m[row * 5 + 4]).round().clamp(0, 255);
    return (ch(0), ch(1), ch(2));
  }
}
