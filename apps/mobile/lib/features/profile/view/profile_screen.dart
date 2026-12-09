import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_avatar.dart';
import '../../auth/view_model/auth_view_model.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  late final TextEditingController _nameController;
  late final TextEditingController _emailController;
  late final TextEditingController _roleController;
  late final TextEditingController _empCodeController;
  late final TextEditingController _phoneController;
  late final TextEditingController _addressController;
  late final TextEditingController _bioController;
  late final TextEditingController _skillsController;
  bool _hasChanges = false;

  @override
  void initState() {
    super.initState();
    final user = ref.read(authViewModelProvider).user;
    final email = user?.email ?? '';
    _nameController = TextEditingController(text: user?.displayName ?? '');
    _emailController = TextEditingController(text: email);
    _roleController = TextEditingController(text: user?.role ?? '');
    _empCodeController = TextEditingController(
      text: user != null && user.id.isNotEmpty
          ? 'EMP-${user.id.replaceAll(RegExp(r'[^0-9A-Za-z]'), '').toUpperCase().padRight(4, '0').substring(0, 4)}'
          : 'EMP-0001',
    );
    _phoneController = TextEditingController();
    _addressController = TextEditingController();
    _bioController = TextEditingController();
    _skillsController = TextEditingController();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _roleController.dispose();
    _empCodeController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _bioController.dispose();
    _skillsController.dispose();
    super.dispose();
  }

  void _saveProfile() {
    FocusScope.of(context).unfocus();
    setState(() => _hasChanges = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Đã lưu thông tin tài khoản.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authViewModelProvider).user;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.close_rounded, color: AppColors.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text(
          'Hồ sơ của bạn',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: _hasChanges ? _saveProfile : null,
            child: Text(
              'Lưu',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: _hasChanges ? AppColors.primary : AppColors.textMuted,
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          Center(
            child: Stack(
              children: [
                AppAvatar(
                  name: user?.displayName ?? 'User',
                  avatarUrl: user?.avatarUrl,
                  size: 88,
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                    child: const Icon(
                      Icons.camera_alt_outlined,
                      size: 14,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Bạn có thể chỉnh sửa thông tin cá nhân tại đây.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              color: AppColors.textSecondary,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 20),

          _ProfileInputField(
            label: 'Tên nhân viên',
            controller: _nameController,
            onChanged: (_) => setState(() => _hasChanges = true),
          ),
          const SizedBox(height: 14),
          _ProfileInputField(
            label: 'Email',
            controller: _emailController,
            readOnly: true,
          ),
          const SizedBox(height: 14),
          _ProfileInputField(
            label: 'Chức vụ',
            controller: _roleController,
            hintText: 'Nhập chức vụ hoặc phòng ban',
            onChanged: (_) => setState(() => _hasChanges = true),
          ),
          const SizedBox(height: 14),
          _ProfileInputField(
            label: 'Mã nhân viên',
            controller: _empCodeController,
            readOnly: true,
          ),
          const SizedBox(height: 14),
          _ProfileInputField(
            label: 'Số điện thoại',
            controller: _phoneController,
            hintText: 'Nhập số điện thoại',
            keyboardType: TextInputType.phone,
            onChanged: (_) => setState(() => _hasChanges = true),
          ),
          const SizedBox(height: 14),
          _ProfileInputField(
            label: 'Địa chỉ',
            controller: _addressController,
            hintText: 'Nhập địa chỉ hoặc địa điểm làm việc',
            onChanged: (_) => setState(() => _hasChanges = true),
          ),
          const SizedBox(height: 14),
          _ProfileInputField(
            label: 'Giới thiệu',
            controller: _bioController,
            hintText: 'Giới thiệu ngắn về bản thân...',
            maxLines: 3,
            onChanged: (_) => setState(() => _hasChanges = true),
          ),
          const SizedBox(height: 14),
          _ProfileInputField(
            label: 'Kỹ năng (cách nhau bằng dấu phẩy)',
            controller: _skillsController,
            hintText: 'Ví dụ: Flutter, Backend, AI',
            onChanged: (_) => setState(() => _hasChanges = true),
          ),
          const SizedBox(height: 24),

          SizedBox(
            width: double.infinity,
            height: 46,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                elevation: 0,
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: _saveProfile,
              child: const Text(
                'Lưu thông tin',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileInputField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final bool readOnly;
  final String? hintText;
  final int maxLines;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;

  const _ProfileInputField({
    required this.label,
    required this.controller,
    this.readOnly = false,
    this.hintText,
    this.maxLines = 1,
    this.keyboardType,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      readOnly: readOnly,
      maxLines: maxLines,
      keyboardType: keyboardType,
      onChanged: onChanged,
      style: TextStyle(
        fontSize: 15,
        color: readOnly ? AppColors.textSecondary : AppColors.textPrimary,
      ),
      decoration: InputDecoration(
        labelText: label,
        hintText: hintText,
        labelStyle: const TextStyle(
          fontSize: 13.5,
          color: AppColors.textSecondary,
        ),
        filled: true,
        fillColor: readOnly ? const Color(0xFFF8FAFC) : Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
        ),
      ),
    );
  }
}
