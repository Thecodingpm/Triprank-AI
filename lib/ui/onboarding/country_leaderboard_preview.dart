import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Country leaderboard preview — onboarding "Where are you driving?"
//
// This screen's whole reason to exist is the national leaderboard, but until
// now it was just a settings row with a country name on it. This shows a
// stylised rank list with the chosen country's flag at the top and the
// user's own row waiting at the bottom, so the leaderboard feels real before
// they've ever seen it. Clearly labelled as a preview — these aren't real
// drivers.
// ─────────────────────────────────────────────────────────────────────────────

/// Converts a 2-letter ISO country code to its flag emoji (each letter maps
/// to a Unicode regional-indicator symbol). Codes that aren't a plain
/// 2-letter country — the list's broader region entries like "019" for the
/// Americas — simply don't resolve to a flag, so the globe icon is kept.
String? flagEmojiForCode(String? code) {
  if (code == null || code.length != 2) return null;
  final upper = code.toUpperCase();
  const base = 0x1F1E6; // regional indicator 'A'
  final codePoints = upper.codeUnits.map((c) {
    if (c < 0x41 || c > 0x5A) return null; // not A-Z
    return base + (c - 0x41);
  });
  if (codePoints.any((c) => c == null)) return null;
  return String.fromCharCodes(codePoints.cast<int>());
}

/// The app's text theme sets Google Fonts' Inter everywhere, and Inter has
/// no flag glyphs — once a Text's font family is set explicitly, Flutter
/// stops auto-falling back to the platform's emoji font for codepoints the
/// chosen font lacks. Every flag Text in onboarding needs this fallback
/// list explicitly, or flags render as blank/missing seemingly at random.
const flagFontFallback = [
  'Apple Color Emoji',
  'Noto Color Emoji',
  'Segoe UI Emoji',
];

// ── Sample driver names ──
//
// A flat "Jordan R. / Avery M. / Sam K." sample reads as a US-only mockup
// once a user outside that culture lands on this screen — it breaks the
// "this is built for me" feeling the whole leaderboard preview is going
// for. Each entry below is a small, deliberately simple set of first-name +
// last-initial samples that read as locally familiar for that country, not
// an attempt at exhaustive, authoritative per-culture naming.
//
// Countries not listed here fall back to a regional bucket (so, say, Oman
// still gets Middle-Eastern-flavoured names instead of American ones), and
// the bucket itself falls back to the original generic set for anything
// left over (uninhabited territories, ambiguous entries, etc).
const Map<String, List<String>> _namesByCountry = {
  'United States': ['Jordan R.', 'Avery M.', 'Sam K.'],
  'United Kingdom': ['Oliver H.', 'Freya T.', 'Jack W.'],
  'Canada': ['Liam T.', 'Olivia B.', 'Noah G.'],
  'Australia': ['Jack M.', 'Chloe W.', 'Lucas B.'],
  'Ireland': ['Aoife M.', 'Cian O.', 'Saoirse K.'],
  'New Zealand': ['Jayden M.', 'Amelia T.', 'Isla P.'],
  'Pakistan': ['Ali R.', 'Ayesha K.', 'Bilal S.'],
  'India': ['Arjun S.', 'Priya N.', 'Rohan M.'],
  'Bangladesh': ['Rafiq H.', 'Nusrat A.', 'Imran K.'],
  'Sri Lanka': ['Kavindu P.', 'Nimasha R.', 'Dinesh S.'],
  'Nepal': ['Sagar T.', 'Puja G.', 'Bikash R.'],
  'Afghanistan': ['Ahmad Z.', 'Zainab N.', 'Hamid K.'],
  'Saudi Arabia': ['Abdullah F.', 'Noura S.', 'Faisal M.'],
  'United Arab Emirates': ['Hamdan A.', 'Mariam K.', 'Omar S.'],
  'Egypt': ['Mohamed T.', 'Yasmin A.', 'Karim S.'],
  'Qatar': ['Rashid A.', 'Maha S.', 'Khalid M.'],
  'Kuwait': ['Fahad A.', 'Dana M.', 'Yousef S.'],
  'Jordan': ['Omar K.', 'Lina H.', 'Hassan R.'],
  'Lebanon': ['Elie K.', 'Maya G.', 'Karim S.'],
  'Türkiye': ['Mehmet Y.', 'Elif K.', 'Emre D.'],
  'Iran': ['Reza M.', 'Niloufar H.', 'Arman S.'],
  'Iraq': ['Ahmed K.', 'Rania S.', 'Hussein M.'],
  'Israel': ['Noam L.', 'Tamar B.', 'Eitan R.'],
  'Morocco': ['Youssef E.', 'Salma B.', 'Amine T.'],
  'Algeria': ['Karim B.', 'Amina Z.', 'Yacine T.'],
  'Tunisia': ['Walid M.', 'Rania K.', 'Sami B.'],
  'Nigeria': ['Chinedu O.', 'Amaka E.', 'Tunde A.'],
  'Kenya': ['Kevin M.', 'Wanjiru K.', 'Brian O.'],
  'South Africa': ['Sipho N.', 'Thandiwe M.', 'Johan P.'],
  'Ghana': ['Kwame A.', 'Ama B.', 'Kofi D.'],
  'Ethiopia': ['Abel T.', 'Hanna G.', 'Dawit M.'],
  'Germany': ['Lukas S.', 'Hannah M.', 'Jonas W.'],
  'France': ['Lucas M.', 'Chloé B.', 'Hugo D.'],
  'Italy': ['Marco R.', 'Giulia B.', 'Luca F.'],
  'Spain': ['Pablo G.', 'Lucía M.', 'Javier R.'],
  'Portugal': ['João S.', 'Beatriz C.', 'Rui M.'],
  'Netherlands': ['Sven V.', 'Eva B.', 'Daan K.'],
  'Belgium': ['Thomas D.', 'Emma V.', 'Lucas P.'],
  'Switzerland': ['Noah M.', 'Lena S.', 'Luca F.'],
  'Austria': ['Lukas G.', 'Anna H.', 'Felix W.'],
  'Sweden': ['Erik L.', 'Alva S.', 'Oskar B.'],
  'Norway': ['Jonas H.', 'Nora A.', 'Magnus S.'],
  'Denmark': ['Mikkel J.', 'Freja N.', 'Lars P.'],
  'Finland': ['Elias K.', 'Aino V.', 'Matias R.'],
  'Poland': ['Jakub N.', 'Zofia W.', 'Kacper M.'],
  'Czechia': ['Jakub N.', 'Tereza H.', 'Matěj K.'],
  'Hungary': ['Bence N.', 'Zsófia K.', 'Dániel T.'],
  'Romania': ['Andrei P.', 'Ioana M.', 'Mihai D.'],
  'Greece': ['Giorgos P.', 'Eleni K.', 'Nikos M.'],
  'Russia': ['Dmitri I.', 'Anastasia V.', 'Nikolai S.'],
  'Ukraine': ['Oleksandr K.', 'Kateryna M.', 'Andriy P.'],
  'China mainland': ['Wei Z.', 'Mei L.', 'Jun C.'],
  'Hong Kong': ['Chun Y.', 'Wing L.', 'Kai T.'],
  'Taiwan': ['Jia-Hao L.', 'Yu-Ting C.', 'Wei C.'],
  'Japan': ['Haruto S.', 'Yui T.', 'Sora K.'],
  'South Korea': ['Min-jun K.', 'Seo-yeon L.', 'Ji-ho P.'],
  'North Korea': ['Chol-su K.', 'Song-i R.', 'Myung-ho P.'],
  'Vietnam': ['Minh N.', 'Linh T.', 'Khanh L.'],
  'Thailand': ['Somchai P.', 'Siriporn K.', 'Anan T.'],
  'Philippines': ['Juan C.', 'Maria S.', 'Mark R.'],
  'Indonesia': ['Budi S.', 'Siti R.', 'Agus P.'],
  'Malaysia': ['Aiman R.', 'Nur A.', 'Hafiz K.'],
  'Singapore': ['Wei Jie T.', 'Hui Min L.', 'Kai Xuan O.'],
  'Myanmar (Burma)': ['Aung K.', 'Thiri S.', 'Zaw M.'],
  'Cambodia': ['Sok V.', 'Sopheak C.', 'Dara K.'],
  'Mongolia': ['Bat-Erdene T.', 'Oyun S.', 'Temuulen G.'],
  'Kazakhstan': ['Nurlan A.', 'Aigerim S.', 'Daulet K.'],
  'Brazil': ['Lucas S.', 'Ana C.', 'Gabriel O.'],
  'Mexico': ['Diego H.', 'María F.', 'Santiago R.'],
  'Argentina': ['Mateo G.', 'Valentina L.', 'Lautaro P.'],
  'Chile': ['Benjamín S.', 'Camila M.', 'Joaquín R.'],
  'Colombia': ['Santiago R.', 'Isabella M.', 'Juan D.'],
  'Peru': ['Sebastián Q.', 'Luciana H.', 'Mateo C.'],
  'Venezuela': ['Carlos M.', 'Gabriela R.', 'Luis P.'],
  'Ecuador': ['Mateo V.', 'Valentina T.', 'Emilio S.'],
  'Cuba': ['Yoel R.', 'Yisel M.', 'Leonardo P.'],
};

const Map<String, List<String>> _namesByRegionBucket = {
  'europeWest': ['Lukas B.', 'Emma S.', 'Liam F.'],
  'europeEast': ['Jakub N.', 'Elena P.', 'Marek H.'],
  'middleEastNorthAfrica': ['Yusuf A.', 'Layla H.', 'Tariq M.'],
  'subSaharanAfrica': ['Kwame A.', 'Amara N.', 'Tendai M.'],
  'southAsia': ['Arjun P.', 'Fatima R.', 'Dinesh S.'],
  'eastAsia': ['Wei C.', 'Yuki T.', 'Jin-ho K.'],
  'southeastAsia': ['Budi S.', 'Mai N.', 'Somchai T.'],
  'centralAsiaCaucasus': ['Nurlan A.', 'Anahit K.', 'Temur R.'],
  'latinAmericaCaribbean': ['Diego M.', 'Camila R.', 'Andre S.'],
  'pacificOceania': ['Mele T.', 'Kailani P.', 'Tane W.'],
  'generic': ['Jordan R.', 'Avery M.', 'Sam K.'],
};

const Map<String, String> _bucketByCode = {
  // Western / Northern Europe + European micro-states
  'AD': 'europeWest', 'IC': 'europeWest', 'EA': 'europeWest',
  'FO': 'europeWest', 'GI': 'europeWest', 'GL': 'europeWest',
  'GG': 'europeWest', 'IS': 'europeWest', 'IM': 'europeWest',
  'JE': 'europeWest', 'LI': 'europeWest', 'LU': 'europeWest',
  'MT': 'europeWest', 'MC': 'europeWest', 'SM': 'europeWest',
  'CQ': 'europeWest', 'SJ': 'europeWest', 'VA': 'europeWest',
  'AX': 'europeWest',
  // Eastern Europe & the Balkans
  'AL': 'europeEast', 'BY': 'europeEast', 'BA': 'europeEast',
  'BG': 'europeEast', 'HR': 'europeEast', 'EE': 'europeEast',
  'XK': 'europeEast', 'LV': 'europeEast', 'LT': 'europeEast',
  'MD': 'europeEast', 'ME': 'europeEast', 'MK': 'europeEast',
  'RS': 'europeEast', 'SK': 'europeEast', 'SI': 'europeEast',
  // Middle East & North Africa
  'BH': 'middleEastNorthAfrica', 'LY': 'middleEastNorthAfrica',
  'OM': 'middleEastNorthAfrica', 'PS': 'middleEastNorthAfrica',
  'SD': 'middleEastNorthAfrica', 'SY': 'middleEastNorthAfrica',
  'EH': 'middleEastNorthAfrica', 'YE': 'middleEastNorthAfrica',
  // Sub-Saharan Africa
  'AO': 'subSaharanAfrica', 'BJ': 'subSaharanAfrica',
  'BW': 'subSaharanAfrica', 'CM': 'subSaharanAfrica',
  'CV': 'subSaharanAfrica', 'CF': 'subSaharanAfrica',
  'TD': 'subSaharanAfrica', 'KM': 'subSaharanAfrica',
  'CG': 'subSaharanAfrica', 'CD': 'subSaharanAfrica',
  'CI': 'subSaharanAfrica', 'DJ': 'subSaharanAfrica',
  'GQ': 'subSaharanAfrica', 'ER': 'subSaharanAfrica',
  'SZ': 'subSaharanAfrica', 'GA': 'subSaharanAfrica',
  'GM': 'subSaharanAfrica', 'GN': 'subSaharanAfrica',
  'GW': 'subSaharanAfrica', 'LS': 'subSaharanAfrica',
  'LR': 'subSaharanAfrica', 'MG': 'subSaharanAfrica',
  'MW': 'subSaharanAfrica', 'ML': 'subSaharanAfrica',
  'MR': 'subSaharanAfrica', 'MU': 'subSaharanAfrica',
  'YT': 'subSaharanAfrica', 'MZ': 'subSaharanAfrica',
  'NA': 'subSaharanAfrica', 'NE': 'subSaharanAfrica',
  'RW': 'subSaharanAfrica', 'RE': 'subSaharanAfrica',
  'SN': 'subSaharanAfrica', 'SC': 'subSaharanAfrica',
  'SL': 'subSaharanAfrica', 'SO': 'subSaharanAfrica',
  'SS': 'subSaharanAfrica', 'ST': 'subSaharanAfrica',
  'TZ': 'subSaharanAfrica', 'TG': 'subSaharanAfrica',
  'UG': 'subSaharanAfrica', 'ZM': 'subSaharanAfrica',
  'ZW': 'subSaharanAfrica', 'SH': 'subSaharanAfrica',
  'BF': 'subSaharanAfrica', 'BI': 'subSaharanAfrica',
  // South Asia
  'BT': 'southAsia', 'MV': 'southAsia',
  // East Asia
  'MO': 'eastAsia',
  // Southeast Asia
  'BN': 'southeastAsia', 'LA': 'southeastAsia', 'TL': 'southeastAsia',
  // Central Asia & the Caucasus
  'AM': 'centralAsiaCaucasus', 'AZ': 'centralAsiaCaucasus',
  'GE': 'centralAsiaCaucasus', 'KG': 'centralAsiaCaucasus',
  'TJ': 'centralAsiaCaucasus', 'TM': 'centralAsiaCaucasus',
  'UZ': 'centralAsiaCaucasus',
  // Latin America & the Caribbean
  'AI': 'latinAmericaCaribbean', 'AG': 'latinAmericaCaribbean',
  'AW': 'latinAmericaCaribbean', 'BS': 'latinAmericaCaribbean',
  'BB': 'latinAmericaCaribbean', 'BZ': 'latinAmericaCaribbean',
  'BM': 'latinAmericaCaribbean', 'VG': 'latinAmericaCaribbean',
  'BQ': 'latinAmericaCaribbean', 'KY': 'latinAmericaCaribbean',
  'CR': 'latinAmericaCaribbean', 'CW': 'latinAmericaCaribbean',
  'DM': 'latinAmericaCaribbean', 'DO': 'latinAmericaCaribbean',
  'SV': 'latinAmericaCaribbean', 'GF': 'latinAmericaCaribbean',
  'GT': 'latinAmericaCaribbean', 'GY': 'latinAmericaCaribbean',
  'HT': 'latinAmericaCaribbean', 'HN': 'latinAmericaCaribbean',
  'JM': 'latinAmericaCaribbean', 'MQ': 'latinAmericaCaribbean',
  'MS': 'latinAmericaCaribbean', 'NI': 'latinAmericaCaribbean',
  'PA': 'latinAmericaCaribbean', 'PY': 'latinAmericaCaribbean',
  'PR': 'latinAmericaCaribbean', 'SR': 'latinAmericaCaribbean',
  'KN': 'latinAmericaCaribbean', 'LC': 'latinAmericaCaribbean',
  'MF': 'latinAmericaCaribbean', 'VC': 'latinAmericaCaribbean',
  'SX': 'latinAmericaCaribbean', 'TT': 'latinAmericaCaribbean',
  'TC': 'latinAmericaCaribbean', 'VI': 'latinAmericaCaribbean',
  'UY': 'latinAmericaCaribbean', 'BL': 'latinAmericaCaribbean',
  'GD': 'latinAmericaCaribbean', 'GP': 'latinAmericaCaribbean',
  // Pacific & Oceania
  'AS': 'pacificOceania', 'CX': 'pacificOceania', 'CC': 'pacificOceania',
  'CK': 'pacificOceania', 'FJ': 'pacificOceania', 'PF': 'pacificOceania',
  'GU': 'pacificOceania', 'KI': 'pacificOceania', 'MH': 'pacificOceania',
  'FM': 'pacificOceania', 'NC': 'pacificOceania', 'NR': 'pacificOceania',
  'NU': 'pacificOceania', 'NF': 'pacificOceania', 'MP': 'pacificOceania',
  'PW': 'pacificOceania', 'PG': 'pacificOceania', 'PN': 'pacificOceania',
  'WS': 'pacificOceania', 'SB': 'pacificOceania', 'TK': 'pacificOceania',
  'TO': 'pacificOceania', 'TV': 'pacificOceania', 'VU': 'pacificOceania',
  'WF': 'pacificOceania', 'QO': 'pacificOceania',
  // Remote / uninhabited territories and anything ambiguous — no sensible
  // regional flavour to reach for, so these keep the original generic set.
  'AQ': 'generic', 'AC': 'generic', 'BV': 'generic', 'CP': 'generic',
  'DG': 'generic', 'GS': 'generic', 'HM': 'generic', 'IO': 'generic',
  'TA': 'generic', 'TF': 'generic', 'UM': 'generic', 'UN': 'generic',
  'FK': 'generic', 'PM': 'generic',
};

List<String> _sampleNamesForCountry(String country, String? code) {
  final byCountry = _namesByCountry[country];
  if (byCountry != null) return byCountry;
  final bucket = code != null ? _bucketByCode[code.toUpperCase()] : null;
  return _namesByRegionBucket[bucket] ?? _namesByRegionBucket['generic']!;
}

class CountryLeaderboardPreview extends StatefulWidget {
  final String country;
  final String? countryCode;

  const CountryLeaderboardPreview({
    super.key,
    required this.country,
    required this.countryCode,
  });

  @override
  State<CountryLeaderboardPreview> createState() =>
      _CountryLeaderboardPreviewState();
}

class _CountryLeaderboardPreviewState extends State<CountryLeaderboardPreview>
    with SingleTickerProviderStateMixin {
  late final AnimationController _reveal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  String? _lastCountry;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _playIfChanged();
  }

  @override
  void didUpdateWidget(CountryLeaderboardPreview old) {
    super.didUpdateWidget(old);
    _playIfChanged();
  }

  void _playIfChanged() {
    if (widget.country == _lastCountry) return;
    _lastCountry = widget.country;
    if (widget.country.isEmpty) {
      _reveal.value = 0;
      return;
    }
    if (MediaQuery.disableAnimationsOf(context)) {
      _reveal.value = 1;
      return;
    }
    HapticFeedback.lightImpact();
    _reveal.forward(from: 0);
  }

  @override
  void dispose() {
    _reveal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.country.isEmpty) return const SizedBox.shrink();
    final flag = flagEmojiForCode(widget.countryCode);
    final sample = _sampleNamesForCountry(widget.country, widget.countryCode);
    return AnimatedBuilder(
      animation: _reveal,
      builder: (context, _) {
        final t = Curves.easeOutCubic.transform(_reveal.value);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, 16 * (1 - t)),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF181818), Color(0xFF101010)],
                ),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: const Color(0xFF2A2A2A)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.35),
                    blurRadius: 24,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _PopIn(
                        play: _reveal.value > 0,
                        child: Container(
                          width: 36,
                          height: 36,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: const Color(0xFF1D1D1D),
                            shape: BoxShape.circle,
                            border: Border.all(color: const Color(0xFF2E2E2E)),
                          ),
                          child: flag != null
                              ? Text(
                                  flag,
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontFamilyFallback: flagFontFallback,
                                  ),
                                )
                              : const Icon(
                                  Icons.public_rounded,
                                  color: Colors.white54,
                                  size: 17,
                                ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'NATIONAL RANKINGS',
                          style: TextStyle(
                            color: const Color(0xFF8A8A8A),
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.6,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.emoji_events_rounded,
                        color: const Color(0xFFFFC94D).withValues(
                          alpha: _fade(_reveal.value, 0.1),
                        ),
                        size: 20,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  for (final (i, entry) in sample.indexed)
                    _RankRow(
                      rank: i + 1,
                      name: entry,
                      score: '${96 - (i * 2)}',
                      reveal: _reveal.value,
                      delay: i * 0.12,
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        const SizedBox(width: 30),
                        Expanded(
                          child: Text(
                            '···',
                            style: TextStyle(
                              color: const Color(
                                0xFF5A5A5A,
                              ).withValues(alpha: _fade(_reveal.value, 0.4)),
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  _RankRow(
                    rank: null,
                    name: 'You',
                    score: '—',
                    reveal: _reveal.value,
                    delay: 0.5,
                    highlight: true,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'A preview — your real rank shows up after your first drive.',
                    style: const TextStyle(
                      color: Color(0xFF6E6E6E),
                      fontSize: 11.5,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  double _fade(double reveal, double delay) =>
      ((reveal - delay) / (1 - delay)).clamp(0.0, 1.0);
}

/// A small circular rank marker — gold/silver/bronze tint for the top 3,
/// neutral grey otherwise — in place of a plain "#1" label, so the top of
/// the list reads as a leaderboard at a glance rather than a numbered list.
class _RankBadge extends StatelessWidget {
  final int? rank;

  const _RankBadge({required this.rank});

  @override
  Widget build(BuildContext context) {
    Color bg;
    Color fg;
    switch (rank) {
      case 1:
        bg = const Color(0xFFFFC94D).withValues(alpha: 0.18);
        fg = const Color(0xFFFFC94D);
      case 2:
        bg = const Color(0xFFD7D7D7).withValues(alpha: 0.14);
        fg = const Color(0xFFE2E2E2);
      case 3:
        bg = const Color(0xFFD08A52).withValues(alpha: 0.18);
        fg = const Color(0xFFE3A670);
      default:
        bg = const Color(0xFF242424);
        fg = const Color(0xFF9A9A9A);
    }
    return Container(
      width: 26,
      height: 26,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
      child: rank == null
          ? Icon(Icons.person_rounded, color: fg, size: 14)
          : Text(
              '$rank',
              style: TextStyle(
                color: fg,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
    );
  }
}

class _RankRow extends StatelessWidget {
  final int? rank;
  final String name;
  final String score;
  final double reveal;
  final double delay;
  final bool highlight;

  const _RankRow({
    required this.rank,
    required this.name,
    required this.score,
    required this.reveal,
    required this.delay,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = Curves.easeOutCubic.transform(
      ((reveal - delay) / (1 - delay)).clamp(0.0, 1.0),
    );
    final row = Row(
      children: [
        _RankBadge(rank: rank),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            name,
            style: TextStyle(
              color: highlight ? Colors.white : const Color(0xFFCFCFCF),
              fontSize: 14,
              fontWeight: highlight ? FontWeight.w700 : FontWeight.w500,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        Text(
          score,
          style: TextStyle(
            color: highlight ? Colors.white : const Color(0xFF9A9A9A),
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
    return Opacity(
      opacity: t,
      child: Transform.translate(
        offset: Offset(14 * (1 - t), 0),
        child: Container(
          margin: EdgeInsets.only(top: highlight ? 6 : 0, bottom: 6),
          padding: highlight
              ? const EdgeInsets.symmetric(horizontal: 10, vertical: 7)
              : const EdgeInsets.symmetric(vertical: 2),
          decoration: highlight
              ? BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.12),
                  ),
                )
              : null,
          child: row,
        ),
      ),
    );
  }
}

/// A brief scale-bounce, played once whenever [play] turns true.
class _PopIn extends StatefulWidget {
  final bool play;
  final Widget child;

  const _PopIn({required this.play, required this.child});

  @override
  State<_PopIn> createState() => _PopInState();
}

class _PopInState extends State<_PopIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
    value: widget.play ? 1 : 0,
  );

  @override
  void didUpdateWidget(_PopIn old) {
    super.didUpdateWidget(old);
    if (widget.play && !old.play) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    child: widget.child,
    builder: (context, child) => Transform.scale(
      scale: Curves.elasticOut.transform(_c.value),
      child: child,
    ),
  );
}
