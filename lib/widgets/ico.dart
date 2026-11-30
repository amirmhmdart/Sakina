import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

/// Sakina's own monoline icon set (24px grid, 1.7 stroke, round caps).
class Ico extends StatelessWidget {
  const Ico(this.name, {super.key, this.size = 22, this.color = const Color(0xFFF5F1FA), this.fill = 'none'});
  final String name;
  final double size;
  final Color color;
  final String fill;

  static const paths = {
    'today': 'M3 17.5h18M6 17.5a6 6 0 0 1 12 0M12 5v2.2M5.3 8.3l1.6 1.6M18.7 8.3l-1.6 1.6',
    'quran': 'M12 6.5C10 5 7 4.5 4 5v13c3-.5 6 0 8 1.5 2-1.5 5-2 8-1.5V5c-3-.5-6 0-8 1.5zM12 6.5v13',
    'shield': 'M12 3l7 3v5c0 5-3.5 8.5-7 10-3.5-1.5-7-5-7-10V6zM9 12l2 2 4-4',
    // the Kaaba, two faces seen from a corner, the kiswa's band and the door
    'kaaba': 'M4 8l8-3 8 3v10l-8 3-8-3zM4 8l8 3 8-3M12 11v10M4 11.6l8 3 8-3M14.6 20v-3.7l2.4-.9v3.7',
    'qibla': 'M3 12a9 9 0 1 0 18 0a9 9 0 1 0-18 0M12 6.5l2.6 7.5L12 12.6 9.4 14z',
    'grid': 'M4 4h6v6H4zM14 4h6v6h-6zM4 14h6v6H4zM14 14h6v6h-6z',
    'bell': 'M6 16v-5a6 6 0 0 1 12 0v5l1.5 2h-15zM10 20.5a2 2 0 0 0 4 0',
    'bellOff': 'M6 16v-5a6 6 0 0 1 9.5-4.9M18 11v5l1.5 2H9M10 20.5a2 2 0 0 0 4 0M4 4l16 16',
    'circle': 'M3 12a9 9 0 1 0 18 0a9 9 0 1 0-18 0',
    'check': 'M3 12a9 9 0 1 0 18 0a9 9 0 1 0-18 0M8 12.5l2.7 2.7L16 9.8',
    'sun': 'M8 12a4 4 0 1 0 8 0a4 4 0 1 0-8 0M12 3v2M12 19v2M3 12h2M19 12h2M5.6 5.6L7 7M17 17l1.4 1.4M5.6 18.4L7 17M17 7l1.4-1.4',
    'moon': 'M19.5 14.5A7.5 7.5 0 1 1 9.5 4.5a6 6 0 0 0 10 10z',
    'mihrab': 'M6 21V11c0-3.5 6-7 6-7s6 3.5 6 7v10M3 21h18M10 21v-5a2 2 0 0 1 4 0v5',
    'beads': 'M10.2 4.8a1.8 1.8 0 1 0 3.6 0a1.8 1.8 0 1 0-3.6 0M4.8 8.4a1.8 1.8 0 1 0 3.6 0a1.8 1.8 0 1 0-3.6 0M15.6 8.4a1.8 1.8 0 1 0 3.6 0a1.8 1.8 0 1 0-3.6 0M6 14.2a1.8 1.8 0 1 0 3.6 0a1.8 1.8 0 1 0-3.6 0M14.4 14.2a1.8 1.8 0 1 0 3.6 0a1.8 1.8 0 1 0-3.6 0M12 16v5M10 21h4',
    'loop': 'M4 12a8 8 0 0 1 14-5.3M20 4v5h-5M20 12a8 8 0 0 1-14 5.3M4 20v-5h5',
    'cal': 'M4 6h16v14H4zM4 10h16M8 3v5M16 3v5',
    'pin': 'M12 21s-6.5-6-6.5-11a6.5 6.5 0 0 1 13 0c0 5-6.5 11-6.5 11zM9.7 10a2.3 2.3 0 1 0 4.6 0a2.3 2.3 0 1 0-4.6 0',
    'sliders': 'M4 7h9M17 7h3M4 17h3M11 17h9M13 7a2 2 0 1 0 4 0a2 2 0 1 0-4 0M7 17a2 2 0 1 0 4 0a2 2 0 1 0-4 0',
    'door': 'M6 21V4h9l3 3v14M3 21h18M12 12h.01',
    'heart': 'M12 20s-7-4.5-7-10a4 4 0 0 1 7-2.6A4 4 0 0 1 19 10c0 5.5-7 10-7 10z',
    'car': 'M5 16V11l2-5h10l2 5v5M3 16h18v3H3zM7 19v2M17 19v2',
    'star': 'M12 3.5l2.6 5.3 5.9.9-4.3 4.1 1 5.8-5.2-2.8-5.2 2.8 1-5.8-4.3-4.1 5.9-.9z',
    // a magic wand with three small sparks: the sky button
    'wand': 'M4 20L15 9M13.5 7.5l3 3M18 3.5v3M16.5 5h3M20.5 9.5v2M19.5 10.5h2M10 4v1.8M9.1 4.9h1.8',
    'back': 'M9 6l6 6-6 6',
    'fwd': 'M15 6l-6 6 6 6',
    'play': 'M8 5.5v13l11-6.5z',
    'pause': 'M7 5h3.5v14H7zM13.5 5H17v14h-3.5z',
    'search': 'M4.5 11a6.5 6.5 0 1 0 13 0a6.5 6.5 0 1 0-13 0M16 16l4.5 4.5',
    'user': 'M12 11a4 4 0 1 0 0-8a4 4 0 1 0 0 8M4 21a8 8 0 0 1 16 0',
    'mail': 'M3 6h18v12H3zM3 7l9 6 9-6',
    'lock': 'M5 11h14v10H5zM8 11V7a4 4 0 0 1 8 0v4',
    'battery': 'M3 8h15v8H3zM21 11v2M6 11v2M9 11v2',
    'alarm': 'M12 21a8 8 0 1 0 0-16a8 8 0 1 0 0 16M12 9v4l2.5 1.5M5 3L2 6M19 3l3 3',
    'close': 'M6 6l12 12M18 6L6 18',
    'plus': 'M12 5v14M5 12h14',
    'minus': 'M5 12h14',
    'sound': 'M4 9.5h3.5L12 6v12l-4.5-3.5H4zM15.5 9a4 4 0 0 1 0 6M18 6.5a7.5 7.5 0 0 1 0 11',
    'hands': 'M8 21v-5l-3-4.5V6.5a1.5 1.5 0 0 1 3 0V11M16 21v-5l3-4.5V6.5a1.5 1.5 0 0 0-3 0V11M8 11l2.5 3V21M16 11l-2.5 3V21',
    'book': 'M5 4.5A1.5 1.5 0 0 1 6.5 3H19v15H6.5A1.5 1.5 0 0 0 5 19.5zM5 19.5A1.5 1.5 0 0 0 6.5 21H19v-3M9 7h6',
    'calc': 'M6 3h12v18H6zM9 7h6M9 12h.01M12 12h.01M15 12h.01M9 15.5h.01M12 15.5h.01M15 15.5h.01M9 19h6',
    'share': 'M15.5 6.5a2.5 2.5 0 1 0 5 0a2.5 2.5 0 1 0-5 0M3.5 12a2.5 2.5 0 1 0 5 0a2.5 2.5 0 1 0-5 0M15.5 17.5a2.5 2.5 0 1 0 5 0a2.5 2.5 0 1 0-5 0M8.2 11l7.6-3.6M8.2 13l7.6 3.6',
    'dawn': 'M3 18h18M7 18a5 5 0 0 1 10 0M12 7v3M12 7l-2 2M12 7l2 2M5 14l1.5.8M19 14l-1.5.8',
    'sunrise': 'M3 18h18M7 18a5 5 0 0 1 10 0M12 4v4M9.5 6.5L12 4l2.5 2.5M4.5 12.5l1.5 1M19.5 12.5l-1.5 1',
    'cloudSun': 'M12 5v1.5M5.6 7.6l1 1M18.4 7.6l-1 1M8.5 12a3.5 3.5 0 0 1 7 0M7 19h10a3 3 0 0 0 0-6 4.5 4.5 0 0 0-8.5 1A2.5 2.5 0 0 0 7 19z',
    'sunset': 'M3 18h18M7 18a5 5 0 0 1 10 0M12 9V4M9.5 6.5L12 9l2.5-2.5M4.5 12.5l1.5 1M19.5 12.5l-1.5 1',
    'download': 'M12 4v11M7.5 10.5L12 15l4.5-4.5M5 19h14',
    'trash': 'M4 7h16M9.5 7V4.5h5V7M6.5 7l1 13h9l1-13M10 11v5M14 11v5',
    'folder': 'M3 6.5A1.5 1.5 0 0 1 4.5 5H9l2 2.5h8.5A1.5 1.5 0 0 1 21 9v9.5a1.5 1.5 0 0 1-1.5 1.5h-15A1.5 1.5 0 0 1 3 18.5z',
    'headphones': 'M4 15v-3a8 8 0 0 1 16 0v3M4 15h3v5H5.5A1.5 1.5 0 0 1 4 18.5zM20 15h-3v5h1.5a1.5 1.5 0 0 0 1.5-1.5z',
    'translate': 'M4 5h8M8 3v2M6 5c0 4 2.5 7 5 8M10 5c0 3-2.5 7-6 9M13 21l4-9 4 9M14.5 18h5',
    'bookmark': 'M6 3.5h12V21l-6-4.5L6 21z',
    'type': 'M5 7V5h14v2M12 5v14M9 19h6',
    'gear': 'M12 9a3 3 0 1 0 0 6a3 3 0 1 0 0-6M19.4 13.5l1.6 1.2-2 3.5-1.9-.7a7 7 0 0 1-1.8 1L15 20.5h-4l-.3-2a7 7 0 0 1-1.8-1l-1.9.7-2-3.5 1.6-1.2a7 7 0 0 1 0-3L5 8.3l2-3.5 1.9.7a7 7 0 0 1 1.8-1L11 2.5h4l.3 2a7 7 0 0 1 1.8 1l1.9-.7 2 3.5-1.6 1.2a7 7 0 0 1 0 3z',
    'flame': 'M12 21c-3.5 0-6-2.5-6-6 0-4 3.5-6 4-10 2.5 2 3 4 3 5.5.8-.6 1.4-1.6 1.6-2.7C17.5 9.5 18 12 18 15c0 3.5-2.5 6-6 6z',
    'instagram': 'M7.5 3h9A4.5 4.5 0 0 1 21 7.5v9a4.5 4.5 0 0 1-4.5 4.5h-9A4.5 4.5 0 0 1 3 16.5v-9A4.5 4.5 0 0 1 7.5 3zM12 15.8a3.8 3.8 0 1 0 0-7.6a3.8 3.8 0 1 0 0 7.6M17.2 6.8h.01',
    'facebook': 'M14.5 21v-7.5h2.6l.4-3h-3V8.6c0-.9.3-1.5 1.6-1.5h1.6V4.4c-.3 0-1.2-.1-2.3-.1-2.3 0-3.9 1.4-3.9 4V10.5H9v3h2.5V21',
    'bulb': 'M9.5 18h5M10.5 21h3M12 3a6 6 0 0 0-3.6 10.8c.7.6 1.1 1.3 1.1 2.2h5c0-.9.4-1.6 1.1-2.2A6 6 0 0 0 12 3z',
    'bug': 'M8.5 9.5a3.5 3.5 0 0 1 7 0V15a3.5 3.5 0 0 1-7 0zM12 10v8.5M4.5 13h4M15.5 13h4M5.5 8.5l3 1.8M18.5 8.5l-3 1.8M5.5 19l3-1.8M18.5 19l-3-1.8M10 6.2L8.6 4.5M14 6.2l1.4-1.7',
    'info': 'M12 21a9 9 0 1 0 0-18a9 9 0 1 0 0 18M12 11v5.5M12 7.8h.01',
    'cloud': 'M7 19h10.5a4 4 0 0 0 .6-7.95A6 6 0 0 0 6.6 10.2 4.5 4.5 0 0 0 7 19z',
    'logout': 'M15 4h3.5A1.5 1.5 0 0 1 20 5.5v13a1.5 1.5 0 0 1-1.5 1.5H15M10 8l-4 4 4 4M6 12h10',
  };

  @override
  Widget build(BuildContext context) {
    final hex = '#${color.toARGB32().toRadixString(16).padLeft(8, '0').substring(2)}';
    final d = paths[name] ?? paths['circle']!;
    final f = fill == 'none' ? 'none' : hex;
    return SvgPicture.string(
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="$f" stroke="$hex" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><path d="$d"/></svg>',
      width: size,
      height: size,
    );
  }
}
