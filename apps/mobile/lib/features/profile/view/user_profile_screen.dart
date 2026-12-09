import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_avatar.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../data/models/chat_model.dart';
import '../../../data/models/post_model.dart';
import '../../../data/repositories/post_repository.dart';
import '../../auth/view_model/auth_view_model.dart';
import '../../chat/view/chat_detail_screen.dart';
import '../../chat/view_model/chat_view_model.dart';
import '../../feed/view_model/feed_view_model.dart';
import '../../feed/widgets/post_card.dart';
import '../../feed/widgets/post_composer_dialog.dart';
import '../../search/view/search_screen.dart';
import 'profile_screen.dart';

enum _UserProfileTab { posts, photos, about }

class UserProfileScreen extends ConsumerStatefulWidget {
  final String? userId;
  final String? displayName;
  final String? avatarUrl;
  final String? role;
  final String? email;

  const UserProfileScreen({
    super.key,
    this.userId,
    this.displayName,
    this.avatarUrl,
    this.role,
    this.email,
  });

  @override
  ConsumerState<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends ConsumerState<UserProfileScreen> {
  _UserProfileTab _activeTab = _UserProfileTab.posts;
  bool _isLoadingPosts = true;
  bool _isFollowing = false;
  List<PostModel> _userPosts = const [];

  @override
  void initState() {
    super.initState();
    _loadUserPosts();
  }

  String get _targetUserId {
    final authId = ref.read(authViewModelProvider).user?.id ?? '';
    return (widget.userId != null && widget.userId!.isNotEmpty)
        ? widget.userId!
        : authId;
  }

  Future<void> _loadUserPosts() async {
    final targetId = _targetUserId;
    if (targetId.isEmpty) {
      setState(() => _isLoadingPosts = false);
      return;
    }
    setState(() => _isLoadingPosts = true);
    final res = await ref
        .read(postRepositoryProvider)
        .getPosts(authorUserId: targetId);
    if (!mounted) return;
    res.when(
      success: (page) {
        setState(() {
          _userPosts = FeedViewModel.orderPosts(page.data);
          _isLoadingPosts = false;
        });
      },
      failure: (_) {
        setState(() => _isLoadingPosts = false);
      },
    );
  }

  List<PostModel> _visiblePosts(List<PostModel> feedPosts, String targetId) {
    final feedMap = {for (final p in feedPosts) p.id: p};
    final merged = <PostModel>[];
    final seen = <String>{};

    for (final p in _userPosts) {
      seen.add(p.id);
      merged.add(feedMap[p.id] ?? p);
    }
    for (final p in feedPosts) {
      if (p.authorUserId == targetId && !seen.contains(p.id)) {
        merged.add(p);
      }
    }

    if (_activeTab == _UserProfileTab.photos) {
      return merged
          .where((p) => p.imageUrl != null && p.imageUrl!.isNotEmpty)
          .toList();
    }
    return FeedViewModel.orderPosts(merged);
  }

  Future<void> _openComposer() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const PostComposerDialog()));
    await _loadUserPosts();
  }

  void _openEditProfile() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const ProfileScreen()));
  }

  Future<void> _openDirectChat({
    required String targetId,
    required String displayName,
    String? avatarUrl,
    String? role,
  }) async {
    final conv = await ref
        .read(chatViewModelProvider.notifier)
        .createDirectChat(
          DirectoryUser(
            id: targetId,
            displayName: displayName,
            avatarKey: avatarUrl,
            jobTitle: role,
          ),
        );
    if (!mounted) return;
    if (conv != null) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ChatDetailScreen(conversation: conv),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Không thể mở cuộc trò chuyện.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final authUser = ref.watch(authViewModelProvider).user;
    final feedPosts = ref.watch(feedViewModelProvider).posts;

    final targetId = (widget.userId != null && widget.userId!.isNotEmpty)
        ? widget.userId!
        : (authUser?.id ?? '');
    final isOwnProfile = authUser != null && targetId == authUser.id;

    final displayName = isOwnProfile
        ? authUser.displayName
        : (widget.displayName?.isNotEmpty == true
              ? widget.displayName!
              : 'Thành viên');
    final avatarUrl = isOwnProfile ? authUser.avatarUrl : widget.avatarUrl;
    final role = isOwnProfile ? authUser.role : widget.role;
    final email = isOwnProfile ? authUser.email : widget.email;

    final posts = _visiblePosts(feedPosts, targetId);
    final topPadding = MediaQuery.paddingOf(context).top;

    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      body: RefreshIndicator(
        onRefresh: _loadUserPosts,
        child: CustomScrollView(
          slivers: [
            // Cover + Overlapping Avatar (like samples 3 & 4)
            SliverToBoxAdapter(
              child: Container(
                color: Colors.white,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        // Cover photo
                        Container(
                          height: 155 + topPadding,
                          width: double.infinity,
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                Color(0xFF1E3A5F),
                                Color(0xFF0D6EFD),
                                Color(0xFF38BDF8),
                              ],
                            ),
                          ),
                        ),
                        // Top bar icons
                        Positioned(
                          top: topPadding + 6,
                          left: 10,
                          right: 10,
                          child: Row(
                            children: [
                              _CoverCircleButton(
                                icon: Icons.arrow_back_ios_new_rounded,
                                onTap: () => Navigator.of(context).pop(),
                              ),
                              const Spacer(),
                              if (isOwnProfile) ...[
                                _CoverCircleButton(
                                  icon: Icons.edit_outlined,
                                  onTap: _openEditProfile,
                                ),
                                const SizedBox(width: 8),
                              ],
                              _CoverCircleButton(
                                icon: Icons.search_rounded,
                                onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => const SearchScreen(),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        // Overlapping circular avatar
                        Positioned(
                          left: 16,
                          bottom: -48,
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                            ),
                            child: Stack(
                              children: [
                                AppAvatar(
                                  name: displayName,
                                  avatarUrl: avatarUrl,
                                  size: 100,
                                ),
                                if (isOwnProfile)
                                  Positioned(
                                    right: 0,
                                    bottom: 0,
                                    child: InkWell(
                                      onTap: _openEditProfile,
                                      child: Container(
                                        width: 32,
                                        height: 32,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFE4E6EB),
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: Colors.white,
                                            width: 2.5,
                                          ),
                                        ),
                                        child: const Icon(
                                          Icons.camera_alt_rounded,
                                          size: 16,
                                          color: AppColors.textPrimary,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 56),

                    // Name, Stats, Bio
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            displayName,
                            style: const TextStyle(
                              fontSize: 23,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${posts.length} bài viết · Openhello Enterprise',
                            style: const TextStyle(
                              fontSize: 14,
                              color: AppColors.textSecondary,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          if (role != null && role.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              role,
                              style: const TextStyle(
                                fontSize: 14.5,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ],
                          const SizedBox(height: 14),

                          // Action Buttons
                          if (isOwnProfile) ...[
                            SizedBox(
                              width: double.infinity,
                              height: 40,
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  elevation: 0,
                                  backgroundColor: AppColors.primary,
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                                onPressed: _openComposer,
                                icon: const Icon(Icons.add_rounded, size: 20),
                                label: const Text(
                                  'Đăng bài viết',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14.5,
                                  ),
                                ),
                              ),
                            ),
                          ] else ...[
                            Row(
                              children: [
                                Expanded(
                                  child: SizedBox(
                                    height: 38,
                                    child: ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        elevation: 0,
                                        backgroundColor: _isFollowing
                                            ? const Color(0xFFE4E6EB)
                                            : AppColors.primary,
                                        foregroundColor: _isFollowing
                                            ? AppColors.textPrimary
                                            : Colors.white,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                      ),
                                      onPressed: () {
                                        setState(
                                          () => _isFollowing = !_isFollowing,
                                        );
                                      },
                                      icon: Icon(
                                        _isFollowing
                                            ? Icons.check_rounded
                                            : Icons.person_add_alt_1_rounded,
                                        size: 18,
                                      ),
                                      label: Text(
                                        _isFollowing
                                            ? 'Đang theo dõi'
                                            : 'Theo dõi',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: SizedBox(
                                    height: 38,
                                    child: ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        elevation: 0,
                                        backgroundColor: const Color(
                                          0xFFE4E6EB,
                                        ),
                                        foregroundColor: AppColors.textPrimary,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                      ),
                                      onPressed: () => _openDirectChat(
                                        targetId: targetId,
                                        displayName: displayName,
                                        avatarUrl: avatarUrl,
                                        role: role,
                                      ),
                                      icon: const Icon(
                                        Icons.maps_ugc_outlined,
                                        size: 18,
                                      ),
                                      label: const Text(
                                        'Nhắn tin',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 14),
                        ],
                      ),
                    ),

                    const Divider(height: 1, color: AppColors.divider),

                    // Horizontal Pill Tabs: Bài viết | Ảnh | Giới thiệu
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          _buildTabPill('Bài viết', _UserProfileTab.posts),
                          const SizedBox(width: 8),
                          _buildTabPill('Ảnh', _UserProfileTab.photos),
                          const SizedBox(width: 8),
                          _buildTabPill('Giới thiệu', _UserProfileTab.about),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 8)),

            // Details card on Bài viết / Giới thiệu tab
            if (_activeTab == _UserProfileTab.posts ||
                _activeTab == _UserProfileTab.about) ...[
              SliverToBoxAdapter(
                child: Container(
                  color: Colors.white,
                  padding: const EdgeInsets.all(16),
                  margin: const EdgeInsets.only(bottom: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Chi tiết',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      _DetailLine(
                        icon: Icons.work_outline_rounded,
                        text: role?.isNotEmpty == true
                            ? role!
                            : 'Thành viên Openhello',
                      ),
                      if (email != null && email.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        _DetailLine(
                          icon: Icons.email_outlined,
                          text: email,
                        ),
                      ],
                      const SizedBox(height: 10),
                      const _DetailLine(
                        icon: Icons.apartment_rounded,
                        text: 'Làm việc tại Openhello Enterprise',
                      ),
                    ],
                  ),
                ),
              ),
            ],

            if (_activeTab == _UserProfileTab.about) ...[
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ] else if (_isLoadingPosts) ...[
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: CircularProgressIndicator()),
              ),
            ] else if (posts.isEmpty) ...[
              SliverFillRemaining(
                hasScrollBody: false,
                child: EmptyState(
                  icon: _activeTab == _UserProfileTab.photos
                      ? Icons.photo_library_outlined
                      : Icons.article_outlined,
                  title: _activeTab == _UserProfileTab.photos
                      ? 'Chưa có hình ảnh nào'
                      : 'Chưa có bài viết nào',
                  subtitle: isOwnProfile
                      ? 'Hãy chia sẻ cập nhật đầu tiên lên trang cá nhân của bạn!'
                      : 'Người dùng này chưa đăng bài viết nào.',
                  actionTitle: isOwnProfile ? 'Đăng bài viết' : null,
                  onAction: isOwnProfile ? _openComposer : null,
                ),
              ),
            ] else ...[
              SliverList(
                delegate: SliverChildBuilderDelegate((context, index) {
                  return PostCard(post: posts[index]);
                }, childCount: posts.length),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTabPill(String label, _UserProfileTab tab) {
    final isSelected = _activeTab == tab;
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => setState(() => _activeTab = tab),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primaryLight : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: isSelected ? AppColors.primary : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _CoverCircleButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _CoverCircleButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.35),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Icon(icon, color: Colors.white, size: 20),
        ),
      ),
    );
  }
}

class _DetailLine extends StatelessWidget {
  final IconData icon;
  final String text;

  const _DetailLine({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 20, color: AppColors.textSecondary),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 14.5,
              color: AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}
