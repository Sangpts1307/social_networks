import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_avatar.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../data/models/channel_model.dart';
import '../../../data/models/post_model.dart';
import '../../../data/repositories/post_repository.dart';
import '../../auth/view_model/auth_view_model.dart';
import '../../feed/view_model/feed_view_model.dart';
import '../../feed/widgets/post_card.dart';
import '../../feed/widgets/post_composer_dialog.dart';
import '../../search/view/search_screen.dart';
import '../view_model/channels_view_model.dart';
import '../widgets/channel_visuals.dart';

enum _ChannelDetailTab { featured, photos, info, members }

class ChannelDetailScreen extends ConsumerStatefulWidget {
  final ChannelModel channel;

  const ChannelDetailScreen({super.key, required this.channel});

  @override
  ConsumerState<ChannelDetailScreen> createState() =>
      _ChannelDetailScreenState();
}

class _ChannelDetailScreenState extends ConsumerState<ChannelDetailScreen> {
  _ChannelDetailTab _activeTab = _ChannelDetailTab.featured;
  bool _sortByPopular = false;
  bool _isLoadingPosts = true;
  bool _isLoadingMembers = false;
  List<PostModel> _posts = const [];
  List<ChannelMemberModel> _members = const [];

  @override
  void initState() {
    super.initState();
    _loadChannelPosts();
    _loadChannelMembers();
  }

  Future<void> _loadChannelPosts() async {
    setState(() => _isLoadingPosts = true);
    final res = await ref
        .read(postRepositoryProvider)
        .getPosts(channelId: widget.channel.id);
    if (!mounted) return;
    res.when(
      success: (page) {
        setState(() {
          _posts = FeedViewModel.orderPosts(page.data);
          _isLoadingPosts = false;
        });
      },
      failure: (_) {
        setState(() => _isLoadingPosts = false);
      },
    );
  }

  Future<void> _loadChannelMembers() async {
    setState(() => _isLoadingMembers = true);
    final res = await ref
        .read(postRepositoryProvider)
        .getChannelMembers(widget.channel.id);
    if (!mounted) return;
    res.when(
      success: (page) {
        setState(() {
          _members = page.data;
          _isLoadingMembers = false;
        });
      },
      failure: (_) {
        setState(() => _isLoadingMembers = false);
      },
    );
  }

  Future<void> _openComposer() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PostComposerDialog(initialChannelId: widget.channel.id),
      ),
    );
    await _loadChannelPosts();
  }

  void _openSearch() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const SearchScreen()));
  }

  void _showMoreSheet(bool isJoined) {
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
              leading: const Icon(Icons.info_outline),
              title: const Text('Thông tin kênh'),
              onTap: () {
                Navigator.pop(ctx);
                setState(() => _activeTab = _ChannelDetailTab.info);
              },
            ),
            ListTile(
              leading: const Icon(Icons.people_outline),
              title: const Text('Xem thành viên'),
              onTap: () {
                Navigator.pop(ctx);
                setState(() => _activeTab = _ChannelDetailTab.members);
              },
            ),
            ListTile(
              leading: Icon(
                isJoined ? Icons.logout_rounded : Icons.group_add_rounded,
                color: isJoined ? AppColors.error : AppColors.primary,
              ),
              title: Text(
                isJoined ? 'Rời khỏi kênh' : 'Tham gia kênh',
                style: TextStyle(
                  color: isJoined ? AppColors.error : AppColors.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onTap: () {
                Navigator.pop(ctx);
                ref
                    .read(channelsViewModelProvider.notifier)
                    .toggleJoin(widget.channel.id);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  List<PostModel> _visiblePosts(List<PostModel> feedPosts) {
    // Merge any live updates from FeedViewModel (e.g. reactions, bookmarks, newly created posts)
    final feedMap = {for (final p in feedPosts) p.id: p};
    final merged = <PostModel>[];
    final seen = <String>{};

    for (final p in _posts) {
      seen.add(p.id);
      merged.add(feedMap[p.id] ?? p);
    }
    for (final p in feedPosts) {
      if (p.channelId == widget.channel.id && !seen.contains(p.id)) {
        merged.add(p);
      }
    }

    var filtered = merged;
    if (_activeTab == _ChannelDetailTab.photos) {
      filtered = merged
          .where((p) => p.imageUrl != null && p.imageUrl!.isNotEmpty)
          .toList();
    }

    if (_sortByPopular) {
      final sorted = [...filtered];
      sorted.sort(
        (a, b) => (b.reactionCount + b.commentCount).compareTo(
          a.reactionCount + a.commentCount,
        ),
      );
      return sorted;
    }

    return FeedViewModel.orderPosts(filtered);
  }

  @override
  Widget build(BuildContext context) {
    final channelsState = ref.watch(channelsViewModelProvider);
    final feedPosts = ref.watch(feedViewModelProvider).posts;
    final authUser = ref.watch(authViewModelProvider).user;

    final isJoined = channelsState.joinedIds.contains(widget.channel.id);
    final style = ChannelVisuals.styleFor(widget.channel);
    final coverUrl = ChannelVisuals.resolveCoverUrl(widget.channel);
    final memberCount = _members.isNotEmpty
        ? _members.length
        : ChannelVisuals.resolveMemberCount(widget.channel);
    final topPadding = MediaQuery.paddingOf(context).top;
    final posts = _visiblePosts(feedPosts);

    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      body: RefreshIndicator(
        onRefresh: () async {
          await Future.wait([_loadChannelPosts(), _loadChannelMembers()]);
        },
        child: CustomScrollView(
          slivers: [
            // Cover image + top overlay buttons
            SliverToBoxAdapter(
              child: Stack(
                children: [
                  SizedBox(
                    height: 190 + topPadding,
                    width: double.infinity,
                    child: Image.network(
                      coverUrl,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              style.bannerColor,
                              style.bannerColor.withValues(alpha: 0.72),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Top gradient scrim for icon legibility
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: 90 + topPadding,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.52),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                  // Back, Search, More buttons
                  Positioned(
                    top: topPadding + 6,
                    left: 10,
                    right: 10,
                    child: Row(
                      children: [
                        _CoverIconButton(
                          icon: Icons.arrow_back_ios_new_rounded,
                          onTap: () => Navigator.of(context).pop(),
                        ),
                        const Spacer(),
                        _CoverIconButton(
                          icon: Icons.search_rounded,
                          onTap: _openSearch,
                        ),
                        const SizedBox(width: 8),
                        _CoverIconButton(
                          icon: Icons.more_horiz_rounded,
                          onTap: () => _showMoreSheet(isJoined),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Brand / Group strip directly below cover
            SliverToBoxAdapter(
              child: Container(
                width: double.infinity,
                color: style.bannerColor,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Text(
                  'Kênh thảo luận Openhello · ${widget.channel.visibility == 'members' ? 'Nhóm nội bộ' : 'Toàn công ty'}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),

            // Group Title, Privacy & Member count, Action Buttons, Pill Tabs
            SliverToBoxAdapter(
              child: Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Group Name + chevron
                    InkWell(
                      onTap: () =>
                          setState(() => _activeTab = _ChannelDetailTab.info),
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              widget.channel.name.toUpperCase(),
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary,
                                letterSpacing: -0.3,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.chevron_right_rounded,
                            size: 24,
                            color: AppColors.textPrimary,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),

                    // Privacy + member count
                    Row(
                      children: [
                        Icon(
                          widget.channel.visibility == 'members'
                              ? Icons.lock_outline_rounded
                              : Icons.public_rounded,
                          size: 16,
                          color: AppColors.textSecondary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          widget.channel.visibility == 'members'
                              ? 'Nhóm riêng tư'
                              : 'Nhóm công khai',
                          style: const TextStyle(
                            fontSize: 13.5,
                            color: AppColors.textSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const Text(
                          ' · ',
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                        Text(
                          '$memberCount thành viên',
                          style: const TextStyle(
                            fontSize: 13.5,
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Action Buttons: [Đã tham gia v] & [+ Đăng bài]
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 38,
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                elevation: 0,
                                backgroundColor: isJoined
                                    ? const Color(0xFFE4E6EB)
                                    : AppColors.primary,
                                foregroundColor: isJoined
                                    ? AppColors.textPrimary
                                    : Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                              ),
                              onPressed: () => ref
                                  .read(channelsViewModelProvider.notifier)
                                  .toggleJoin(widget.channel.id),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    isJoined
                                        ? Icons.groups_rounded
                                        : Icons.group_add_rounded,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    isJoined ? 'Đã tham gia' : 'Tham gia',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                    ),
                                  ),
                                  if (isJoined) ...[
                                    const SizedBox(width: 2),
                                    const Icon(
                                      Icons.arrow_drop_down_rounded,
                                      size: 18,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: SizedBox(
                            height: 38,
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                elevation: 0,
                                backgroundColor: style.bannerColor,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                              ),
                              onPressed: _openComposer,
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.edit_square, size: 17),
                                  SizedBox(width: 6),
                                  Text(
                                    'Đăng bài',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Horizontal Pill Tabs
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _buildTabPill(
                            label: 'Nổi bật',
                            tab: _ChannelDetailTab.featured,
                            showDot: true,
                          ),
                          const SizedBox(width: 8),
                          _buildTabPill(
                            label: 'Ảnh',
                            tab: _ChannelDetailTab.photos,
                          ),
                          const SizedBox(width: 8),
                          _buildTabPill(
                            label: 'Thông tin',
                            tab: _ChannelDetailTab.info,
                          ),
                          const SizedBox(width: 8),
                          _buildTabPill(
                            label: 'Thành viên',
                            tab: _ChannelDetailTab.members,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SliverToBoxAdapter(
              child: Divider(height: 1, thickness: 1, color: AppColors.divider),
            ),

            // Quick Composer Row (shown on post tabs)
            if (_activeTab == _ChannelDetailTab.featured ||
                _activeTab == _ChannelDetailTab.photos) ...[
              SliverToBoxAdapter(
                child: Container(
                  color: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      AppAvatar(
                        name: authUser?.displayName ?? 'User',
                        avatarUrl: authUser?.avatarUrl,
                        size: 38,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: _openComposer,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF0F2F5),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Text(
                              'Bạn đang nghĩ gì thế?',
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 14,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton(
                        icon: const Icon(
                          Icons.photo_library_outlined,
                          color: Color(0xFF10B981),
                        ),
                        tooltip: 'Ảnh',
                        onPressed: _openComposer,
                      ),
                    ],
                  ),
                ),
              ),

              const SliverToBoxAdapter(child: SizedBox(height: 8)),

              // Sort / Filter bar
              SliverToBoxAdapter(
                child: Container(
                  color: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      InkWell(
                        onTap: () =>
                            setState(() => _sortByPopular = !_sortByPopular),
                        child: Row(
                          children: [
                            Text(
                              _sortByPopular ? 'Phù hợp nhất' : 'Mới nhất',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 20,
                              color: AppColors.textSecondary,
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      InkWell(
                        onTap: () =>
                            setState(() => _sortByPopular = !_sortByPopular),
                        borderRadius: BorderRadius.circular(8),
                        child: const Padding(
                          padding: EdgeInsets.all(4),
                          child: Icon(
                            Icons.tune_rounded,
                            size: 20,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SliverToBoxAdapter(
                child: Divider(
                  height: 1,
                  thickness: 1,
                  color: AppColors.divider,
                ),
              ),
            ],

            // Tab Body
            if (_activeTab == _ChannelDetailTab.info) ...[
              SliverToBoxAdapter(child: _buildInfoSection(memberCount)),
            ] else if (_activeTab == _ChannelDetailTab.members) ...[
              SliverToBoxAdapter(child: _buildMembersSection()),
            ] else if (_isLoadingPosts) ...[
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: CircularProgressIndicator()),
              ),
            ] else if (posts.isEmpty) ...[
              SliverFillRemaining(
                hasScrollBody: false,
                child: EmptyState(
                  icon: _activeTab == _ChannelDetailTab.photos
                      ? Icons.photo_library_outlined
                      : Icons.article_outlined,
                  title: _activeTab == _ChannelDetailTab.photos
                      ? 'Chưa có hình ảnh nào'
                      : 'Chưa có bài viết trong kênh này',
                  subtitle:
                      'Hãy bắt đầu cuộc thảo luận đầu tiên cùng các thành viên!',
                  actionTitle: 'Đăng bài ngay',
                  onAction: _openComposer,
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

  Widget _buildTabPill({
    required String label,
    required _ChannelDetailTab tab,
    bool showDot = false,
  }) {
    final isSelected = _activeTab == tab;
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => setState(() => _activeTab = tab),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primaryLight : const Color(0xFFF0F2F5),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: isSelected ? AppColors.primary : AppColors.textPrimary,
              ),
            ),
            if (showDot && isSelected) ...[
              const SizedBox(width: 5),
              Container(
                width: 6,
                height: 6,
                decoration: const BoxDecoration(
                  color: AppColors.primary,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildInfoSection(int memberCount) {
    return Container(
      color: Colors.white,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Giới thiệu kênh',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            widget.channel.description?.isNotEmpty == true
                ? widget.channel.description!
                : 'Không gian trao đổi và chia sẻ thông tin nội bộ của nhóm ${widget.channel.name}.',
            style: const TextStyle(
              fontSize: 14.5,
              height: 1.45,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 16),
          _InfoRow(
            icon: widget.channel.visibility == 'members'
                ? Icons.lock_outline_rounded
                : Icons.public_rounded,
            title: widget.channel.visibility == 'members'
                ? 'Kênh riêng tư'
                : 'Kênh công khai',
            subtitle: widget.channel.visibility == 'members'
                ? 'Chỉ thành viên trong kênh mới xem được bài viết.'
                : 'Mọi thành viên trong tổ chức đều có thể xem và tham gia.',
          ),
          const SizedBox(height: 12),
          _InfoRow(
            icon: Icons.groups_outlined,
            title: '$memberCount thành viên',
            subtitle: 'Chính sách tham gia: ${widget.channel.membershipPolicy == 'managed' ? 'Cần phê duyệt' : 'Tự do tham gia'}',
          ),
        ],
      ),
    );
  }

  Widget _buildMembersSection() {
    if (_isLoadingMembers) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_members.isEmpty) {
      return Container(
        color: Colors.white,
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(24),
        child: const Center(
          child: Text(
            'Danh sách thành viên đang được cập nhật.',
            style: TextStyle(color: AppColors.textSecondary),
          ),
        ),
      );
    }

    return Container(
      color: Colors.white,
      margin: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Text(
              'Thành viên (${_members.length})',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          ..._members.map(
            (m) => ListTile(
              leading: AppAvatar(name: m.userId, size: 40),
              title: Text(
                m.userId,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                m.memberRole == 'owner'
                    ? 'Quản trị viên'
                    : m.memberRole == 'moderator'
                    ? 'Điều phối viên'
                    : 'Thành viên',
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CoverIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _CoverIconButton({required this.icon, required this.onTap});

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

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _InfoRow({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: AppColors.textPrimary),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
