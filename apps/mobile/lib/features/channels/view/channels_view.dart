import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/models/channel_model.dart';
import '../view_model/channels_view_model.dart';
import '../widgets/channel_visuals.dart';
import 'channel_detail_screen.dart';
import 'create_channel_dialog.dart';

class ChannelsView extends ConsumerStatefulWidget {
  final VoidCallback? onSwitchToFeed;

  const ChannelsView({super.key, this.onSwitchToFeed});

  @override
  ConsumerState<ChannelsView> createState() => _ChannelsViewState();
}

class _ChannelsViewState extends ConsumerState<ChannelsView> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openCreateDialog() {
    showDialog(context: context, builder: (_) => const CreateChannelDialog());
  }

  void _navigateToChannelDetail(ChannelModel channel) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ChannelDetailScreen(channel: channel)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final channelsState = ref.watch(channelsViewModelProvider);

    ref.listen(channelsViewModelProvider.select((s) => s.toastMessage), (
      prev,
      next,
    ) {
      if (next != null && next.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(next), duration: const Duration(seconds: 2)),
        );
        ref.read(channelsViewModelProvider.notifier).clearToast();
      }
    });

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        title: const Text(
          'Kênh thảo luận',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
            letterSpacing: -0.3,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_box_outlined, size: 24),
            tooltip: 'Tạo kênh',
            onPressed: _openCreateDialog,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () =>
            ref.read(channelsViewModelProvider.notifier).loadChannels(),
        child: ListView(
          padding: const EdgeInsets.only(top: 4, bottom: 24),
          children: [
            // Search Input
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: TextField(
                controller: _searchController,
                onChanged: (v) {
                  setState(() {});
                  ref
                      .read(channelsViewModelProvider.notifier)
                      .setSearchQuery(v);
                },
                decoration: InputDecoration(
                  hintText: 'Tìm kiếm kênh thảo luận...',
                  hintStyle: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 14,
                  ),
                  prefixIcon: const Icon(
                    Icons.search,
                    size: 20,
                    color: AppColors.textSecondary,
                  ),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 18),
                          onPressed: () {
                            _searchController.clear();
                            setState(() {});
                            ref
                                .read(channelsViewModelProvider.notifier)
                                .setSearchQuery('');
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: const Color(0xFFF0F2F5),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),

            // Section 1: Kênh đã tham gia
            _buildSectionHeader(
              'Kênh đã tham gia (${channelsState.joinedChannels.length})',
            ),
            if (channelsState.joinedChannels.isEmpty) ...[
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Text(
                  'Bạn chưa tham gia kênh nào.',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 14),
                ),
              ),
            ] else ...[
              ...channelsState.joinedChannels.map(
                (ch) => _buildChannelRow(ch, true),
              ),
            ],

            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Divider(height: 1, thickness: 1, color: AppColors.divider),
            ),

            // Section 2: Khám phá kênh mới
            _buildSectionHeader(
              'Khám phá kênh mới (${channelsState.exploreChannels.length})',
            ),
            if (channelsState.exploreChannels.isEmpty) ...[
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Text(
                  'Đã tham gia tất cả các kênh!',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 14),
                ),
              ),
            ] else ...[
              ...channelsState.exploreChannels.map(
                (ch) => _buildChannelRow(ch, false),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        ),
      ),
    );
  }

  Widget _buildChannelRow(ChannelModel channel, bool isJoined) {
    final memberCount = ChannelVisuals.resolveMemberCount(channel);
    final subtitleText =
        channel.description != null && channel.description!.isNotEmpty
        ? channel.description!
        : '$memberCount thành viên';

    return InkWell(
      onTap: () => _navigateToChannelDetail(channel),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        child: Row(
          children: [
            ChannelLogo(channel: channel, size: 50, borderRadius: 12),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    channel.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15.5,
                      color: AppColors.textPrimary,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      if (isJoined) ...[
                        Container(
                          width: 7,
                          height: 7,
                          margin: const EdgeInsets.only(right: 6),
                          decoration: const BoxDecoration(
                            color: AppColors.primary,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                      Expanded(
                        child: Text(
                          subtitleText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              height: 34,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  backgroundColor: isJoined
                      ? const Color(0xFFF0F2F5)
                      : AppColors.primary,
                  foregroundColor: isJoined
                      ? AppColors.textPrimary
                      : Colors.white,
                  side: BorderSide.none,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  minimumSize: const Size(0, 34),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () {
                  ref
                      .read(channelsViewModelProvider.notifier)
                      .toggleJoin(channel.id);
                },
                child: Text(
                  isJoined ? 'Đã tham gia' : 'Tham gia',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
