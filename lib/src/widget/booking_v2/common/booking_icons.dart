import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:medical/res/R.dart';

/// The design's two-tone icons, which the Material set has in one colour only.
class BookingIcon extends StatelessWidget {
  /// Handset with orange waves: "Hỗ trợ" and the hotline.
  const BookingIcon.support({super.key, this.size = 20, this.color})
      : _shape = _support;

  /// Video camera with a cross: an online visit.
  const BookingIcon.online({super.key, this.size = 20, this.color})
      : _shape = _online;

  /// Speech bubble with orange dots: the Zalo chat.
  const BookingIcon.chat({super.key, this.size = 20, this.color})
      : _shape = _chat;

  final double size;

  /// The main tone; the app's green by default.
  final Color? color;
  final String Function(String main, String accent) _shape;

  static String _support(String main, String accent) => '''
<path fill="$main" d="M6.62 10.79c1.44 2.83 3.76 5.14 6.59 6.59l2.2-2.2c.27-.27.67-.36 1.02-.24 1.12.37 2.33.57 3.57.57.55 0 1 .45 1 1V20c0 .55-.45 1-1 1-9.39 0-17-7.61-17-17 0-.55.45-1 1-1h3.5c.55 0 1 .45 1 1 0 1.25.2 2.45.57 3.57.11.35.03.74-.25 1.02l-2.2 2.2z"/>
<path fill="none" stroke="$accent" stroke-width="2" stroke-linecap="round" d="M13 7.6A4.4 4.4 0 0 1 16.6 11.2M13 3.4A8.6 8.6 0 0 1 20.8 11.2"/>''';

  static String _online(String main, String accent) => '''
<rect x="2" y="5" width="14" height="14" rx="2.4" fill="$main"/>
<path fill="none" stroke="#FFFFFF" stroke-width="2.6" stroke-linecap="round" d="M9 8.9V15.1M5.9 12H12.1"/>
<path fill="$accent" stroke="$accent" stroke-width="1" stroke-linejoin="round" d="M17.2 12L22 7.6V16.4Z"/>''';

  static String _chat(String main, String accent) => '''
<path fill="$main" d="M4 3H20A2 2 0 0 1 22 5V15.5A2 2 0 0 1 20 17.5H12L7.5 21.5V17.5H4A2 2 0 0 1 2 15.5V5A2 2 0 0 1 4 3Z"/>
<circle cx="7.4" cy="10.3" r="1.4" fill="$accent"/>
<circle cx="12" cy="10.3" r="1.4" fill="$accent"/>
<circle cx="16.6" cy="10.3" r="1.4" fill="$accent"/>''';

  static String _hex(Color c) => [
        '#',
        for (final v in [c.r, c.g, c.b])
          (v * 255).round().toRadixString(16).padLeft(2, '0'),
      ].join();

  @override
  Widget build(BuildContext context) => SvgPicture.string(
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
        '${_shape(_hex(color ?? R.color.accentColor), _hex(R.color.color0xffE5B440))}'
        '</svg>',
        width: size,
        height: size,
        excludeFromSemantics: true,
      );
}

/// Marks [logo] as an online clinic (HF2-1, HF5, HF9): the camera badge hangs
/// over its bottom right corner.
class BookingOnlineBadge extends StatelessWidget {
  const BookingOnlineBadge({super.key, required this.logo});

  final Widget logo;

  @override
  Widget build(BuildContext context) => Stack(
        clipBehavior: Clip.none,
        children: [
          logo,
          Positioned(
            right: -8,
            bottom: -8,
            child: Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: R.color.white,
                shape: BoxShape.circle,
                border: Border.all(color: R.color.backgroundColorNew),
              ),
              child: const BookingIcon.online(size: 15),
            ),
          ),
        ],
      );
}
