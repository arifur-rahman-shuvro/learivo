/// JavaScript's Math.round rounds halves up (towards +infinity); Dart's rounds away from zero.
/// The web app's rules were written with the JavaScript behaviour, so we copy it exactly.
double jsRound(double x) => (x + 0.5).floorToDouble();
