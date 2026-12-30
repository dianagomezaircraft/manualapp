import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/claim.dart';
import '../../models/claim_message.dart';
import '../../services/auth_service.dart';
import '../../services/claim_reads.dart';
import '../../services/claims_service.dart';
import '../../services/messages_repository.dart';
import '../../theme/claims_theme.dart';
import '../../widgets/app_bottom_navigation.dart';
import '../../widgets/claims/claim_conversation_gate.dart';
import '../../widgets/claims/claims_widgets.dart';
import 'claim_messages_screen.dart';

class ClaimDetailScreen extends StatefulWidget {
  const ClaimDetailScreen({
    super.key,
    required this.claimId,
    this.loadClaim,
    this.moduleEnabled,
    this.messages,
  });
  final String claimId;

  /// Replaceable in tests; default to the API.
  final Future<ClaimsResult<Claim>> Function(String id)? loadClaim;
  final ModuleCheck? moduleEnabled;
  final MessagesRepository? messages;

  @override
  State<ClaimDetailScreen> createState() => _ClaimDetailScreenState();
}

class _ClaimDetailScreenState extends State<ClaimDetailScreen>
    with WidgetsBindingObserver {
  bool _moduleOn = false;
  Claim? _claim;
  bool _loading = true;
  bool _updating = false;
  String? _error;
  String? _actionError;
  bool _isAdmin = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Reloads the module state and the unread indicator.
    if (state == AppLifecycleState.resumed && !_loading) _load();
  }

  ModuleCheck get _checkModule =>
      widget.moduleEnabled ?? ClaimsService.instance.conversationEnabled;

  Future<void> _loadModule() async {
    final on = await _checkModule();
    if (mounted) setState(() => _moduleOn = on);
  }

  Future<void> _openConversation(Claim claim) async {
    await Navigator.push(
      context,
      claimConversationRoute(
        claimId: claim.id,
        claimNumber: claim.number,
        moduleEnabled: _checkModule,
        repository: widget.messages,
      ),
    );
    // Read messages clear the indicator; the module may have been switched off.
    if (mounted) await _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _actionError = null;
    });
    _loadModule(); // Not awaited: it must not delay the claim.
    final role = await AuthService().getUserRole();
    _isAdmin = role.toUpperCase() == 'SUPER_ADMIN';
    final cached = ClaimsService.instance.byId(widget.claimId);
    if (cached != null) {
      _claim = cached;
    }
    final checkpoint = ClaimReads.instance.checkpoint();
    final result = await (widget.loadClaim ?? ClaimsService.instance.getClaim)(
        widget.claimId);
    if (!mounted) return;
    if (!result.success || result.data == null) {
      setState(() {
        _loading = false;
        _error = result.error ?? 'Claim not found';
      });
      return;
    }
    final claim = result.data!;
    ClaimReads.instance.refreshed([claim], checkpoint);
    setState(() {
      _claim = claim;
      _loading = false;
    });
  }

  bool get _canUpload {
    final status = _claim?.status;
    return status == ClaimStatus.open || status == ClaimStatus.awaitingYou;
  }

  bool get _canDelete => _claim?.status == ClaimStatus.open;

  Future<String?> _freshUrl(ClaimAttachment attachment) async {
    if (attachment.hasFreshUrl) return attachment.url;
    final claim = _claim;
    if (claim == null || attachment.id == null || attachment.id!.isEmpty) {
      return attachment.url;
    }
    final result = await ClaimsService.instance.attachmentUrl(
      claimId: claim.id,
      attachmentId: attachment.id!,
    );
    if (result.success && result.data != null && result.data!.isNotEmpty) {
      return result.data;
    }
    return attachment.url;
  }

  Future<void> _openAttachment(ClaimAttachment attachment) async {
    setState(() {
      _updating = true;
      _actionError = null;
    });
    final url = await _freshUrl(attachment);
    if (!mounted) return;
    setState(() => _updating = false);
    final uri = url == null ? null : Uri.tryParse(url);
    if (uri == null ||
        !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (!mounted) return;
      setState(() => _actionError = 'Could not open the file.');
    }
  }

  Future<void> _deleteAttachment(ClaimAttachment attachment) async {
    final claim = _claim;
    if (claim == null ||
        !_canDelete ||
        attachment.id == null ||
        attachment.id!.isEmpty ||
        _updating) {
      return;
    }
    setState(() => _updating = true);
    final result = await ClaimsService.instance.deleteAttachment(
      claimId: claim.id,
      attachmentId: attachment.id!,
    );
    if (!mounted) return;
    setState(() => _updating = false);
    if (!result.success || result.data == null) {
      setState(() => _actionError = result.error);
      return;
    }
    setState(() => _claim = result.data);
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

  Future<void> _addFile() async {
    final claim = _claim;
    if (claim == null || _updating || !_canUpload) return;
    final choice = await pickClaimAttachments(context);
    if (choice == null || !mounted) return;
    final (photo, picked) = choice;
    final files = <ClaimAttachment>[];
    for (final file in picked.files) {
      final bytes = file.bytes;
      if (bytes == null) continue;
      files.add(ClaimAttachment(
        name: file.name,
        sizeLabel: '',
        isPhoto: photo,
        bytes: bytes,
        path: kIsWeb ? null : file.path,
      ));
    }
    if (files.isEmpty) return;
    setState(() => _updating = true);
    final result = await ClaimsService.instance.uploadFiles(
      claimId: claim.id,
      files: files,
      alreadyAttached: claim.attachments.length,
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
                              'Claim reference ${claim.number}',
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
                          _meta('AC registry',
                              claim.registration ?? '—'),
                          _meta('Date of loss', loss),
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
                      if (_moduleOn) ...[
                        const SizedBox(height: 14),
                        _conversationButton(claim),
                      ],
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        child: NavyButton(
                          label: 'View messages',
                          icon: Icons.chat_bubble_outline,
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => ClaimMessagesScreen(
                                claimId: claim.id,
                                claimNumber: claim.number,
                              ),
                            ),
                          ),
                        ),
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
                              final url = a.hasFreshUrl ? a.url : null;
                              return InkWell(
                                onTap: () => _openAttachment(a),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: SizedBox(
                                    width: 96,
                                    height: 72,
                                    child: a.isPhoto && !a.isVideo && url != null
                                        ? Image.network(
                                            url,
                                            fit: BoxFit.cover,
                                            errorBuilder: (_, __, ___) =>
                                                ColoredBox(
                                              color: const Color(0xFFE8EEF5),
                                              child: Icon(
                                                Icons.broken_image_outlined,
                                                color: Colors.grey[500],
                                              ),
                                            ),
                                          )
                                        : ColoredBox(
                                            color: const Color(0xFFE8EEF5),
                                            child: Icon(
                                              a.isVideo
                                                  ? Icons.videocam_outlined
                                                  : a.isPhoto
                                                      ? Icons.photo_outlined
                                                      : Icons.attach_file,
                                              color: Colors.grey[500],
                                            ),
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
                        if (claim.attachments.isNotEmpty)
                          ...claim.attachments.map((a) => Material(
                                color: Colors.transparent,
                                child: ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: a.isPhoto && !a.isVideo && a.hasFreshUrl
                                    ? ClipRRect(
                                        borderRadius: BorderRadius.circular(6),
                                        child: Image.network(
                                          a.url!,
                                          width: 40,
                                          height: 40,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) =>
                                              const Icon(
                                            Icons.image_outlined,
                                            color: ClaimsTheme.navy,
                                          ),
                                        ),
                                      )
                                    : Icon(
                                        a.isVideo
                                            ? Icons.videocam_outlined
                                            : a.isPhoto
                                                ? Icons.image_outlined
                                                : Icons.picture_as_pdf_outlined,
                                        color: ClaimsTheme.navy,
                                      ),
                                title: Text(a.name,
                                    style: const TextStyle(
                                        fontFamily: 'Inter', fontSize: 13)),
                                onTap: () => _openAttachment(a),
                                trailing: _canDelete
                                    ? IconButton(
                                        icon: const Icon(Icons.delete_outline),
                                        onPressed: () => _deleteAttachment(a),
                                      )
                                    : null,
                              ),
                              )),
                        if (_canUpload)
                          TextButton.icon(
                            style: TextButton.styleFrom(
                                foregroundColor: ClaimsTheme.navy),
                            onPressed: _addFile,
                            icon: const Icon(Icons.attach_file),
                            label: const Text('Add attachment'),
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
      bottomNavigationBar: const AppBottomNavigation(
        selectedIndex: -1,
        showIndicator: true,
      ),
    );
  }

  Widget _conversationButton(Claim claim) {
    final unread = ClaimReads.instance.unread(claim);
    return Badge(
      isLabelVisible: unread > 0,
      backgroundColor: ClaimsTheme.error,
      offset: const Offset(-12, -4),
      label: Semantics(
        label: 'New messages',
        child: Text(formatUnreadBadge(unread) ?? ''),
      ),
      child: SizedBox(
        width: double.infinity,
        child: NavyButton(
          label: 'Conversation',
          icon: Icons.chat_bubble_outline,
          onPressed: () => _openConversation(claim),
        ),
      ),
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
