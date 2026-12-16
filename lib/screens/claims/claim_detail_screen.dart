import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/claim.dart';
import '../../services/auth_service.dart';
import '../../services/claims_service.dart';
import '../../theme/claims_theme.dart';
import '../../widgets/app_bottom_navigation.dart';
import '../../widgets/claims/claims_widgets.dart';

class ClaimDetailScreen extends StatefulWidget {
  const ClaimDetailScreen({super.key, required this.claimId});
  final String claimId;

  @override
  State<ClaimDetailScreen> createState() => _ClaimDetailScreenState();
}

class _ClaimDetailScreenState extends State<ClaimDetailScreen> {
  Claim? _claim;
  bool _loading = true;
  bool _updating = false;
  String? _error;
  String? _actionError;
  bool _isAdmin = false;
  final Map<String, String> _signedUrls = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _actionError = null;
    });
    final role = await AuthService().getUserRole();
    _isAdmin = role.toUpperCase() == 'SUPER_ADMIN' ||
        role.toUpperCase() == 'ADMIN';
    final cached = ClaimsService.instance.byId(widget.claimId);
    if (cached != null) {
      _claim = cached;
    }
    final result = await ClaimsService.instance.getClaim(widget.claimId);
    if (!mounted) return;
    if (!result.success || result.data == null) {
      setState(() {
        _loading = false;
        _error = result.error ?? 'Claim not found';
      });
      return;
    }
    final claim = result.data!;
    await _resolveUrls(claim);
    if (!mounted) return;
    setState(() {
      _claim = claim;
      _loading = false;
    });
  }

  Future<void> _resolveUrls(Claim claim) async {
    for (final a in claim.attachments) {
      final key = a.id ?? a.name;
      if (a.url != null && a.url!.isNotEmpty) {
        _signedUrls[key] = a.url!;
        continue;
      }
      if (a.id == null || a.id!.isEmpty) continue;
      final url = await ClaimsService.instance.attachmentUrl(
        claimId: claim.id,
        attachmentId: a.id!,
      );
      if (url.success && url.data != null) {
        _signedUrls[a.id!] = url.data!;
      }
    }
  }

  List<ClaimStatus> _nextStatuses(ClaimStatus current) {
    switch (current) {
      case ClaimStatus.open:
        return const [ClaimStatus.inReview];
      case ClaimStatus.inReview:
        return const [
          ClaimStatus.awaitingYou,
          ClaimStatus.settled,
          ClaimStatus.closed
        ];
      case ClaimStatus.awaitingYou:
        return const [
          ClaimStatus.inReview,
          ClaimStatus.settled,
          ClaimStatus.closed
        ];
      case ClaimStatus.settled:
        return const [ClaimStatus.closed];
      case ClaimStatus.closed:
        return const [];
    }
  }

  Future<void> _changeStatus(ClaimStatus next) async {
    final claim = _claim;
    if (claim == null || _updating) return;
    setState(() => _updating = true);
    final result = await ClaimsService.instance.updateStatus(
      id: claim.id,
      status: next,
      expectedStatus: claim.status,
    );
    if (!mounted) return;
    setState(() => _updating = false);
    if (!result.success || result.data == null) {
      setState(() => _actionError = result.error);
      return;
    }
    setState(() => _claim = result.data);
  }

  Future<void> _addFile({required bool photo}) async {
    final claim = _claim;
    if (claim == null || _updating) return;
    setState(() => _updating = true);
    final attachment = ClaimAttachment(
      name: photo
          ? 'photo_${claim.attachments.length + 1}.jpg'
          : 'attachment_${claim.attachments.length + 1}.pdf',
      sizeLabel: photo ? '' : '120 KB',
      isPhoto: photo,
      mimeType: photo ? 'image/jpeg' : 'application/pdf',
    );
    final result = await ClaimsService.instance.addAttachments(
      id: claim.id,
      attachments: [attachment],
    );
    if (!mounted) return;
    setState(() => _updating = false);
    if (!result.success) {
      setState(() => _actionError = result.error);
      return;
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _claim == null) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator(color: ClaimsTheme.navy)),
      );
    }
    final claim = _claim;
    if (claim == null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_error ?? 'Claim not found',
                    textAlign: TextAlign.center),
                TextButton(onPressed: _load, child: const Text('Retry')),
              ],
            ),
          ),
        ),
      );
    }
    final loss = claim.lossDate == null
        ? '—'
        : DateFormat('dd MMM yyyy').format(claim.lossDate!);
    final photos = claim.attachments.where((a) => a.isPhoto).toList();
    final thumbs = photos.isNotEmpty
        ? photos
        : claim.attachments;
    final statusColor = p2StatusColor(claim.status);
    final liability = claim.type == ClaimType.liability
        ? (claim.fields['claimDamage'] ?? claim.damage ?? 'Reported')
        : 'None reported';

    return Scaffold(
      backgroundColor: ClaimsTheme.page,
      body: Column(
        children: [
          const ClaimsP2Header(
            selected: ClaimsP2Tab.mine,
            subtitle: ClaimsTheme.p2Subtitle,
          ),
          Expanded(
            child: RefreshIndicator(
              color: ClaimsTheme.navy,
              onRefresh: _load,
              child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                const Text(
                  'CLAIM TRACKING',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w700,
                    fontSize: 11,
                    letterSpacing: 0.8,
                    color: ClaimsTheme.gold,
                  ),
                ),
                const SizedBox(height: 4),
                const Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Claim detail',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.w800,
                          fontSize: 28,
                          color: ClaimsTheme.navy,
                        ),
                      ),
                    ),
                    Icon(Icons.assignment_outlined,
                        color: ClaimsTheme.gold, size: 28),
                  ],
                ),
                const SizedBox(height: 12),
                WhiteCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              claim.number,
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                                color: ClaimsTheme.navy,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              claim.status.p2Label,
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                                color: statusColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      P2StageBar(stage: claim.status.p2Stage),
                      const SizedBox(height: 16),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _meta('Claim type', claim.type.label),
                          _meta('Aircraft type', claim.aircraftType ?? '—'),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _meta('Aircraft registration',
                              claim.registration ?? '—'),
                          _meta('Date of loss / damage (if known)', loss),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _meta(
                            'Cause of loss and/or damage',
                            claim.cause ??
                                claim.fields['cause'] ??
                                claim.location ??
                                '—',
                          ),
                          _meta('Liability claim', liability),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _block(
                        'Brief details of damage',
                        claim.damage ??
                            claim.fields['description'] ??
                            '—',
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Photos',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: ClaimsTheme.navy,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (thumbs.isEmpty)
                        Text(
                          'No photos attached yet.',
                          style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 13,
                              color: Colors.grey[600]),
                        )
                      else
                        SizedBox(
                          height: 72,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: thumbs.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(width: 8),
                            itemBuilder: (_, i) {
                              final a = thumbs[i];
                              final url = _signedUrls[a.id ?? a.name] ?? a.url;
                              return ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: SizedBox(
                                  width: 96,
                                  height: 72,
                                  child: url == null || url.isEmpty
                                      ? ColoredBox(
                                          color: const Color(0xFFE8EEF5),
                                          child: Icon(Icons.photo_outlined,
                                              color: Colors.grey[500]),
                                        )
                                      : Image.network(
                                          url,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) =>
                                              ColoredBox(
                                            color: const Color(0xFFE8EEF5),
                                            child: Icon(
                                                Icons.broken_image_outlined,
                                                color: Colors.grey[500]),
                                          ),
                                        ),
                                ),
                              );
                            },
                          ),
                        ),
                      const SizedBox(height: 12),
                      if (_actionError != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            _actionError!,
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 12,
                              color: Color(0xFFE24C4B),
                            ),
                          ),
                        ),
                      if (_updating)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Center(
                            child: SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ),
                        )
                      else ...[
                        Row(
                          children: [
                            TextButton.icon(
                              onPressed: () => _addFile(photo: true),
                              icon: const Icon(Icons.photo_camera_outlined),
                              label: const Text('Add photo'),
                            ),
                            TextButton.icon(
                              onPressed: () => _addFile(photo: false),
                              icon: const Icon(Icons.attach_file),
                              label: const Text('Attach a file'),
                            ),
                          ],
                        ),
                        if (_isAdmin &&
                            _nextStatuses(claim.status).isNotEmpty)
                          Wrap(
                            spacing: 8,
                            children: [
                              for (final s in _nextStatuses(claim.status))
                                OutlinedButton(
                                  onPressed: () => _changeStatus(s),
                                  child: Text('Mark ${s.label}'),
                                ),
                            ],
                          ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: const AppBottomNavigation(selectedIndex: -1),
    );
  }

  Widget _meta(String label, String value) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(
                  fontFamily: 'Inter', fontSize: 11, color: Colors.grey[500])),
          const SizedBox(height: 2),
          Text(
            value.trim().isEmpty ? '—' : value,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w700,
              fontSize: 13,
              color: ClaimsTheme.navy,
            ),
          ),
        ],
      ),
    );
  }

  Widget _block(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: TextStyle(
                fontFamily: 'Inter', fontSize: 11, color: Colors.grey[500])),
        const SizedBox(height: 2),
        Text(
          value.trim().isEmpty ? '—' : value,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w600,
            fontSize: 13,
            height: 1.35,
            color: ClaimsTheme.navy,
          ),
        ),
      ],
    );
  }
}
