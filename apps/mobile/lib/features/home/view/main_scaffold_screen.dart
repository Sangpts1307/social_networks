import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../channels/view/channels_view.dart';
import '../../chat/view/chat_list_view.dart';
import '../../chat/view_model/chat_view_model.dart';
import '../../feed/view/feed_view.dart';
import '../../feed/view_model/feed_view_model.dart';
import '../../menu/view/menu_view.dart';
import '../../notifications/view/notifications_view.dart';

class MainScaffoldScreen extends ConsumerStatefulWidget {
  const MainScaffoldScreen({super.key});

  @override
  ConsumerState<MainScaffoldScreen> createState() => _MainScaffoldScreenState();
}

class _MainScaffoldScreenState extends ConsumerState<MainScaffoldScreen> {
  int _currentIndex = 0;
  Timer? _chatRefreshTimer;

  @override
  void initState() {
    super.initState();
    _chatRefreshTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      ref.read(chatViewModelProvider.notifier).loadChatData();
    });
  }

  @override
  void dispose() {
    _chatRefreshTimer?.cancel();
    super.dispose();
  }

  void _onTabSelected(int index) {
    setState(() => _currentIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final unreadChats = ref
        .watch(chatViewModelProvider)
        .conversations
        .fold<int>(0, (total, chat) => total + chat.unreadCount);
    final List<Widget> pages = [
      const FeedView(),
      ChannelsView(onSwitchToFeed: () => setState(() => _currentIndex = 0)),
      const ChatListView(),
      NotificationsView(
        onOpenChannel: (id) {
          ref.read(feedViewModelProvider.notifier).selectChannel(id);
          setState(() => _currentIndex = 0);
        },
      ),
      MenuView(
        onSwitchToChannels: () => setState(() => _currentIndex = 1),
        onSwitchToSaved: () {
          setState(() => _currentIndex = 0);
        },
      ),
    ];

    final items = [
      _NavTabItem(
        icon: Icons.home_outlined,
        activeIcon: Icons.home_rounded,
        label: 'Bảng tin',
      ),
      _NavTabItem(
        icon: Icons.groups_outlined,
        activeIcon: Icons.groups_rounded,
        label: 'Kênh',
      ),
      _NavTabItem(
        icon: Icons.maps_ugc_outlined,
        activeIcon: Icons.maps_ugc_rounded,
        label: 'Tin nhắn',
        badgeCount: unreadChats,
      ),
      _NavTabItem(
        icon: Icons.notifications_none_rounded,
        activeIcon: Icons.notifications_rounded,
        label: 'Thông báo',
      ),
      _NavTabItem(
        icon: Icons.menu_rounded,
        activeIcon: Icons.menu_rounded,
        label: 'Menu',
      ),
    ];

    return Scaffold(
      body: IndexedStack(index: _currentIndex, children: pages),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: AppColors.border, width: 0.5)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 60,
            child: Row(
              children: List.generate(items.length, (index) {
                final item = items[index];
                final isSelected = _currentIndex == index;
                final color = isSelected
                    ? AppColors.primary
                    : AppColors.textPrimary;

                Widget iconWidget = Icon(
                  isSelected ? item.activeIcon : item.icon,
                  size: 25,
                  color: color,
                );

                if (item.badgeCount > 0) {
                  iconWidget = Badge(
                    backgroundColor: const Color(0xFFE41E3F),
                    textColor: Colors.white,
                    label: Text(
                      item.badgeCount > 99 ? '99+' : '${item.badgeCount}',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: iconWidget,
                  );
                }

                return Expanded(
                  child: InkWell(
                    onTap: () => _onTabSelected(index),
                    splashColor: Colors.transparent,
                    highlightColor: Colors.transparent,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.start,
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          height: 3,
                          width: isSelected ? 48 : 0,
                          decoration: const BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.vertical(
                              bottom: Radius.circular(3),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        iconWidget,
                        const SizedBox(height: 3),
                        Text(
                          item.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: isSelected
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: isSelected
                                ? AppColors.primary
                                : AppColors.navInactive,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavTabItem {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final int badgeCount;

  const _NavTabItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    this.badgeCount = 0,
  });
}
