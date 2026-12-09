import 'package:flutter/material.dart';

import '../../../data/models/channel_model.dart';

class ChannelVisualStyle {
  final String logoUrl;
  final String coverUrl;
  final Color bannerColor;
  final IconData icon;
  final int defaultMembers;

  const ChannelVisualStyle({
    required this.logoUrl,
    required this.coverUrl,
    required this.bannerColor,
    required this.icon,
    required this.defaultMembers,
  });
}

class ChannelVisuals {
  static const List<ChannelVisualStyle> _palette = [
    ChannelVisualStyle(
      logoUrl:
          'https://images.unsplash.com/photo-1522071820081-009f0129c71c?w=240&auto=format&fit=crop&q=80',
      coverUrl:
          'https://images.unsplash.com/photo-1522071820081-009f0129c71c?w=1000&auto=format&fit=crop&q=80',
      bannerColor: Color(0xFF0D4C63),
      icon: Icons.apartment_rounded,
      defaultMembers: 248,
    ),
    ChannelVisualStyle(
      logoUrl:
          'https://images.unsplash.com/photo-1518770660439-4636190af475?w=240&auto=format&fit=crop&q=80',
      coverUrl:
          'https://images.unsplash.com/photo-1558494949-ef010cbdcc31?w=1000&auto=format&fit=crop&q=80',
      bannerColor: Color(0xFF0F3D5E),
      icon: Icons.memory_rounded,
      defaultMembers: 124,
    ),
    ChannelVisualStyle(
      logoUrl:
          'https://images.unsplash.com/photo-1495474472287-4d71bcdd2085?w=240&auto=format&fit=crop&q=80',
      coverUrl:
          'https://images.unsplash.com/photo-1517245386807-bb43f82c33c4?w=1000&auto=format&fit=crop&q=80',
      bannerColor: Color(0xFF14532D),
      icon: Icons.coffee_rounded,
      defaultMembers: 165,
    ),
    ChannelVisualStyle(
      logoUrl:
          'https://images.unsplash.com/photo-1561070791-2526d30994b5?w=240&auto=format&fit=crop&q=80',
      coverUrl:
          'https://images.unsplash.com/photo-1558655146-9f40138edfeb?w=1000&auto=format&fit=crop&q=80',
      bannerColor: Color(0xFF3B2F63),
      icon: Icons.palette_rounded,
      defaultMembers: 78,
    ),
    ChannelVisualStyle(
      logoUrl:
          'https://images.unsplash.com/photo-1529156069898-49953e39b3ac?w=240&auto=format&fit=crop&q=80',
      coverUrl:
          'https://images.unsplash.com/photo-1529156069898-49953e39b3ac?w=1000&auto=format&fit=crop&q=80',
      bannerColor: Color(0xFF7C2D12),
      icon: Icons.diversity_3_rounded,
      defaultMembers: 192,
    ),
    ChannelVisualStyle(
      logoUrl:
          'https://images.unsplash.com/photo-1460925895917-afdab827c52f?w=240&auto=format&fit=crop&q=80',
      coverUrl:
          'https://images.unsplash.com/photo-1552664730-d307ca884978?w=1000&auto=format&fit=crop&q=80',
      bannerColor: Color(0xFF1E3A5F),
      icon: Icons.trending_up_rounded,
      defaultMembers: 110,
    ),
  ];

  static ChannelVisualStyle styleFor(ChannelModel channel) {
    final key = '${channel.id}:${channel.name}'.toLowerCase();
    if (key.contains('general') || key.contains('toàn công ty')) {
      return _palette[0];
    }
    if (key.contains('tech') || key.contains('ai') || key.contains('knowledge')) {
      return _palette[1];
    }
    if (key.contains('life') || key.contains('đời sống') || key.contains('chia sẻ')) {
      return _palette[2];
    }
    if (key.contains('design') || key.contains('thiết kế')) {
      return _palette[3];
    }
    if (key.contains('culture') || key.contains('hr') || key.contains('văn hóa')) {
      return _palette[4];
    }
    if (key.contains('kinh doanh') || key.contains('business') || key.contains('sales')) {
      return _palette[5];
    }
    final hash = channel.id.codeUnits.fold<int>(0, (acc, c) => acc + c);
    return _palette[hash % _palette.length];
  }

  static String resolveLogoUrl(ChannelModel channel) {
    if (channel.logoUrl != null && channel.logoUrl!.isNotEmpty) {
      return channel.logoUrl!;
    }
    return styleFor(channel).logoUrl;
  }

  static String resolveCoverUrl(ChannelModel channel) {
    if (channel.coverUrl != null && channel.coverUrl!.isNotEmpty) {
      return channel.coverUrl!;
    }
    return styleFor(channel).coverUrl;
  }

  static int resolveMemberCount(ChannelModel channel) {
    return channel.memberCount ?? styleFor(channel).defaultMembers;
  }
}

class ChannelLogo extends StatelessWidget {
  final ChannelModel channel;
  final double size;
  final double borderRadius;

  const ChannelLogo({
    super.key,
    required this.channel,
    this.size = 48,
    this.borderRadius = 12,
  });

  @override
  Widget build(BuildContext context) {
    final style = ChannelVisuals.styleFor(channel);
    final logoUrl = ChannelVisuals.resolveLogoUrl(channel);

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(
        width: size,
        height: size,
        child: Image.network(
          logoUrl,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _fallback(style),
          loadingBuilder: (context, child, loadingProgress) {
            if (loadingProgress == null) return child;
            return _fallback(style);
          },
        ),
      ),
    );
  }

  Widget _fallback(ChannelVisualStyle style) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            style.bannerColor,
            style.bannerColor.withValues(alpha: 0.78),
          ],
        ),
      ),
      child: Center(
        child: Icon(style.icon, color: Colors.white, size: size * 0.48),
      ),
    );
  }
}
