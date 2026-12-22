import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../models/store_access.dart';
import '../repositories/store_access_repository.dart';

class StoreMembersScreen extends StatefulWidget {
  const StoreMembersScreen({super.key, required this.access});

  final StoreAccess access;

  @override
  State<StoreMembersScreen> createState() => _StoreMembersScreenState();
}

class _StoreMembersScreenState extends State<StoreMembersScreen> {
  final _repository = StoreAccessRepository();
  List<StoreMember> _members = [];
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final members = await _repository.fetchMembers(widget.access.ownerId);
      if (!mounted) return;
      setState(() {
        _members = members;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Gagal memuat anggota warung.';
        _isLoading = false;
      });
    }
  }

  Future<void> _inviteCashier() async {
    final controller = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('UNDANG KASIR'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(
            labelText: 'Email kasir',
            hintText: 'kasir@warung.id',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('BATAL'),
          ),
          FilledButton(
            onPressed: () {
              if (!controller.text.contains('@')) {
                ScaffoldMessenger.of(dialogContext).showSnackBar(
                  const SnackBar(
                    content: Text('Format email kasir tidak valid.'),
                  ),
                );
                return;
              }
              Navigator.of(dialogContext).pop(true);
            },
            child: const Text('KIRIM UNDANGAN'),
          ),
        ],
      ),
    );

    final email = controller.text.trim();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      controller.dispose();
    });
    if (confirmed != true) return;

    try {
      await _repository.inviteCashier(
        ownerId: widget.access.ownerId,
        email: email,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Undangan dikirim ke $email.')),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal mengundang kasir: $e'),
          backgroundColor: AppColors.signalRed,
        ),
      );
    }
  }

  Future<void> _deactivate(StoreMember member) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('NONAKTIFKAN KASIR?'),
        content: Text(
          '${member.email} tidak lagi dapat membuka data warung.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('BATAL'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.signalRed,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('NONAKTIFKAN'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await _repository.deactivateMember(
        ownerId: widget.access.ownerId,
        memberId: member.id,
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal menonaktifkan kasir: $e'),
          backgroundColor: AppColors.signalRed,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ANGGOTA WARUNG')),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.ink),
            )
          : _errorMessage != null
              ? Center(child: Text(_errorMessage!))
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: _members.length,
                  separatorBuilder: (_, __) =>
                      const Divider(color: AppColors.rule),
                  itemBuilder: (_, index) {
                    final member = _members[index];
                    final isOwner = member.role == StoreRole.owner;
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        backgroundColor:
                            isOwner ? AppColors.ink : AppColors.paper,
                        foregroundColor:
                            isOwner ? AppColors.surface : AppColors.ink,
                        child: Icon(
                          isOwner
                              ? Icons.workspace_premium_sharp
                              : Icons.point_of_sale_sharp,
                        ),
                      ),
                      title: Text(member.email),
                      subtitle: Text(
                        '${isOwner ? 'Pemilik' : 'Kasir'} • ${member.isActive ? 'Aktif' : 'Nonaktif'}',
                      ),
                      trailing: !isOwner && member.isActive
                          ? TextButton(
                              onPressed: () => _deactivate(member),
                              child: const Text(
                                'NONAKTIFKAN',
                                style: TextStyle(
                                  color: AppColors.signalRed,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            )
                          : null,
                    );
                  },
                ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _inviteCashier,
        backgroundColor: AppColors.ink,
        foregroundColor: AppColors.surface,
        icon: const Icon(Icons.person_add_alt_1_sharp),
        label: const Text('UNDANG KASIR'),
      ),
    );
  }
}
