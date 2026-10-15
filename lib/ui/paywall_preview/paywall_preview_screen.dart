import 'package:flutter/material.dart';

/// Local design sandbox. No billing SDK, entitlements, or purchase calls.
class PaywallPreviewScreen extends StatefulWidget {
  const PaywallPreviewScreen({super.key});
  @override
  State<PaywallPreviewScreen> createState() => _PaywallPreviewScreenState();
}

class _PaywallPreviewScreenState extends State<PaywallPreviewScreen> {
  int design = 0;
  int plan = 1;
  static const names = ['Compact tabs', 'Plan cards', 'Feature comparison'];
  static const plans = ['Monthly', 'Yearly', 'Lifetime'];
  static const prices = ['PKR 3,499', 'PKR 21,999', 'PKR 49,999'];
  static const benefits = [
    'Detailed driving insights',
    '3D route replays',
    'HUD and cockpit mode',
    'Mileage report exports',
  ];

  Widget feature(String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      children: [
        const Icon(Icons.check, size: 20),
        const SizedBox(width: 12),
        Expanded(child: Text(text)),
      ],
    ),
  );

  Widget get selector => SegmentedButton<int>(
    segments: List.generate(
      3,
      (i) => ButtonSegment(value: i, label: Text(plans[i])),
    ),
    selected: {plan},
    showSelectedIcon: false,
    onSelectionChanged: (v) => setState(() => plan = v.first),
    style: ButtonStyle(
      foregroundColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Colors.black : Colors.white,
      ),
      backgroundColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Colors.white : Colors.black,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Theme(
    data: ThemeData.dark().copyWith(
      scaffoldBackgroundColor: Colors.black,
      splashFactory: InkRipple.splashFactory,
      colorScheme: const ColorScheme.dark(
        primary: Colors.white,
        onPrimary: Colors.black,
      ),
    ),
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Test paywalls', style: TextStyle(fontSize: 18)),
        backgroundColor: Colors.black,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Previous design',
                    onPressed: () => setState(() => design = (design + 2) % 3),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Expanded(
                    child: Text(
                      '${design + 1} / 3 · ${names[design]}',
                      textAlign: TextAlign.center,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Next design',
                    onPressed: () => setState(() => design = (design + 1) % 3),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
            ),
            const Text(
              'PREVIEW · Sample prices · No purchases',
              style: TextStyle(fontSize: 11, color: Colors.white54),
            ),
            Expanded(
              child: SingleChildScrollView(
                key: ValueKey(design),
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 16),
                    const Text(
                      'More from\nevery drive.',
                      style: TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.w600,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Explore TripRank Pro',
                      style: TextStyle(color: Colors.white60),
                    ),
                    const SizedBox(height: 24),
                    if (design == 2) ...[
                      const Row(
                        children: [
                          Expanded(child: Text('Features')),
                          Text('Free    Pro'),
                        ],
                      ),
                      const Divider(),
                      for (final b in benefits)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Row(
                            children: [
                              Expanded(child: Text(b)),
                              const Text('—       ✓'),
                            ],
                          ),
                        ),
                    ] else ...[
                      for (final b in benefits.take(3)) feature(b),
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: const Text(
                          'See all Pro features',
                          style: TextStyle(fontSize: 14),
                        ),
                        children: [feature(benefits.last)],
                      ),
                    ],
                    if (design == 1) ...[
                      const SizedBox(height: 20),
                      for (int i = 0; i < 3; i++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Material(
                            color: const Color(0xFF141414),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                              side: BorderSide(
                                color: plan == i
                                    ? Colors.white
                                    : Colors.white24,
                              ),
                            ),
                            child: ListTile(
                              onTap: () => setState(() => plan = i),
                              leading: Icon(
                                plan == i
                                    ? Icons.radio_button_checked
                                    : Icons.radio_button_unchecked,
                              ),
                              title: Text(plans[i]),
                              subtitle: Text(
                                i == 2
                                    ? 'Pay once'
                                    : i == 1
                                    ? 'Billed yearly'
                                    : 'Billed monthly',
                              ),
                              trailing: Text(prices[i]),
                            ),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
              decoration: const BoxDecoration(
                color: Colors.black,
                border: Border(top: BorderSide(color: Colors.white12)),
              ),
              child: Column(
                children: [
                  if (design != 1) selector,
                  const SizedBox(height: 12),
                  Text(
                    '${prices[plan]}${plan == 2
                        ? ' once'
                        : plan == 1
                        ? ' / year'
                        : ' / month'}',
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    plan == 2
                        ? 'One-time payment. No subscription.'
                        : 'Renews ${plan == 1 ? 'yearly' : 'monthly'}. Cancel anytime.',
                    style: const TextStyle(color: Colors.white60, fontSize: 12),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                      onPressed: () =>
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Preview only — no purchase was made.',
                              ),
                            ),
                          ),
                      child: Text(
                        plan == 2
                            ? 'Unlock lifetime access'
                            : 'Continue with ${plans[plan].toLowerCase()}',
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Design sandbox · Features shown are sample copy',
                    style: TextStyle(fontSize: 10, color: Colors.white38),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
