import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_avatar.dart';
import '../../../core/widgets/duotone_icons.dart';
import '../../auth/view/change_password_screen.dart';
import '../../auth/view_model/auth_view_model.dart';
import '../../library/view/library_screen.dart';
import '../../profile/view/profile_screen.dart';
import '../../profile/view/user_profile_screen.dart';

class MenuView extends ConsumerStatefulWidget {
  final VoidCallback? onSwitchToChannels;
  final VoidCallback? onSwitchToSaved;

  const MenuView({super.key, this.onSwitchToChannels, this.onSwitchToSaved});

  @override
  ConsumerState<MenuView> createState() => _MenuViewState();
}

class _MenuViewState extends ConsumerState<MenuView> {
  String _statusLabel = 'Trực tuyến';
  String _customStatus = '';

  void _openProfile(BuildContext context) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const ProfileScreen()));
  }

  void _openUserProfile(BuildContext context) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const UserProfileScreen()));
  }

  void _openLibrary(BuildContext context) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const LibraryScreen()));
  }

  void _openStatusDialog() {
    final controller = TextEditingController(text: _customStatus);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cập nhật trạng thái'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            hintText: 'Ví dụ: Đang họp, Đang tập trung...',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Hủy'),
          ),
          TextButton(
            onPressed: () {
              setState(() => _customStatus = controller.text.trim());
              Navigator.of(ctx).pop();
            },
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
  }

  void _openSettingsSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            ListTile(
              leading: const DuotoneIcon(DuotoneIconType.library, size: 22),
              title: const Text('Thư viện tri thức'),
              subtitle: const Text('Tài liệu, cẩm nang nội bộ'),
              onTap: () {
                Navigator.pop(ctx);
                _openLibrary(context);
              },
            ),
            ListTile(
              leading: const DuotoneIcon(DuotoneIconType.settings, size: 22),
              title: const Text('Đổi mật khẩu'),
              onTap: () {
                Navigator.pop(ctx);
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const ChangePasswordScreen(),
                  ),
                );
              },
            ),
            const ListTile(
              leading: DuotoneIcon(DuotoneIconType.info, size: 22),
              title: Text('Về Openhello'),
              subtitle: Text('Phiên bản 1.0.0'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  void _confirmLogout(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xác nhận đăng xuất'),
        content: const Text(
          'Bạn có chắc chắn muốn đăng xuất khỏi ứng dụng không?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Hủy'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              ref.read(authViewModelProvider.notifier).logout();
            },
            child: const Text('Đăng xuất', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authViewModelProvider).user;
    final email = user?.email ?? '';
    final handle = email.contains('@')
        ? '@${email.split('@').first}'
        : (user?.role ?? '');

    return Scaffold(
      backgroundColor: Colors.white,
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          // Top Profile Header with distinct background
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              color: Color(0xFFF1F5F9),
              border: Border(
                bottom: BorderSide(color: AppColors.border, width: 0.8),
              ),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 22),
                child: InkWell(
                  onTap: () => _openUserProfile(context),
                  borderRadius: BorderRadius.circular(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Stack(
                        children: [
                          AppAvatar(
                            name: user?.displayName ?? 'User',
                            avatarUrl: user?.avatarUrl,
                            size: 76,
                          ),
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                color: AppColors.success,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: const Color(0xFFF1F5F9),
                                  width: 2.5,
                                ),
                              ),
                              child: const Icon(
                                Icons.check,
                                size: 13,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(
                        user?.displayName ?? 'Thành viên',
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                          letterSpacing: -0.3,
                        ),
                      ),
                      if (handle.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          handle,
                          style: const TextStyle(
                            fontSize: 14,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),

          const SizedBox(height: 6),

          // Group 1: Online + Cập nhật trạng thái
          InkWell(
            onTap: () {
              setState(() {
                _statusLabel = _statusLabel == 'Trực tuyến'
                    ? 'Đang bận'
                    : 'Trực tuyến';
              });
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              child: Row(
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: _statusLabel == 'Trực tuyến'
                          ? AppColors.success
                          : AppColors.warning,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      _statusLabel == 'Trực tuyến'
                          ? Icons.check
                          : Icons.do_not_disturb_on,
                      size: 14,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Text(
                    _statusLabel,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          _buildMenuRow(
            icon: const DuotoneIcon(DuotoneIconType.status, size: 22),
            title: _customStatus.isEmpty ? 'Cập nhật trạng thái' : _customStatus,
            onTap: _openStatusDialog,
          ),

          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20, vertical: 4),
            child: Divider(height: 1, color: AppColors.border),
          ),

          // Group 2: Hồ sơ của bạn + Cài đặt
          _buildMenuRow(
            icon: const DuotoneIcon(DuotoneIconType.profileBadge, size: 22),
            title: 'Hồ sơ của bạn',
            onTap: () => _openProfile(context),
          ),
          _buildMenuRow(
            icon: const DuotoneIcon(DuotoneIconType.settings, size: 22),
            title: 'Cài đặt',
            onTap: () => _openSettingsSheet(context),
          ),

          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20, vertical: 4),
            child: Divider(height: 1, color: AppColors.border),
          ),

          // Group 3: Bài viết đã lưu + Kênh thảo luận
          _buildMenuRow(
            icon: const DuotoneIcon(DuotoneIconType.bookmark, size: 22),
            title: 'Bài viết đã lưu',
            onTap: () => widget.onSwitchToSaved?.call(),
          ),
          _buildMenuRow(
            icon: const DuotoneIcon(DuotoneIconType.channels, size: 22),
            title: 'Kênh thảo luận',
            onTap: () => widget.onSwitchToChannels?.call(),
          ),

          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20, vertical: 4),
            child: Divider(height: 1, color: AppColors.border),
          ),

          // Logout Outlined Button (like sample 4)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
            child: SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.error,
                  side: const BorderSide(color: AppColors.error, width: 1.2),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () => _confirmLogout(context),
                child: const Text(
                  'Đăng xuất',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMenuRow({
    required Widget icon,
    required String title,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        child: Row(
          children: [
            SizedBox(width: 24, height: 24, child: Center(child: icon)),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
