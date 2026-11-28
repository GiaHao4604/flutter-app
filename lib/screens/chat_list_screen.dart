import 'package:flutter/material.dart';
import 'package:flutter_application_1/models/chat_models.dart';
import 'package:flutter_application_1/screens/chat_detail_screen.dart';
import 'package:flutter_application_1/services/auth_api_service.dart';
import 'package:flutter_application_1/services/auth_session_service.dart';
import 'package:flutter_application_1/services/chat_api_service.dart';
import 'package:google_fonts/google_fonts.dart';

class ChatListScreen extends StatefulWidget {
  const ChatListScreen({super.key, required this.currentUserId, this.onBack});

  final int currentUserId;
  final VoidCallback? onBack;

  @override
  State<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends State<ChatListScreen> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  final ChatApiService _chatApiService = ChatApiService();
  List<ChatConversation> _conversations = [];
  bool _isLoading = true;
  String? _error;
  int? _resolvedUserId;

  final TextEditingController _searchController = TextEditingController();
  List<Map<String, dynamic>> _searchResults = [];
  bool _isSearchingUsers = false;

  String _formatDate(String isoString) {
    if (isoString.isEmpty) return '';
    final dt = DateTime.tryParse(isoString);
    if (dt == null) return isoString.replaceFirst('T', ' ').split('.').first;
    final localDt = dt.toLocal();
    final now = DateTime.now();

    final hours = localDt.hour.toString().padLeft(2, '0');
    final minutes = localDt.minute.toString().padLeft(2, '0');

    if (localDt.year == now.year && localDt.month == now.month && localDt.day == now.day) {
      return '$hours:$minutes';
    } else {
      return '$hours:$minutes • ${localDt.day}/${localDt.month}';
    }
  }

  @override
  void initState() {
    super.initState();
    _resolvedUserId = widget.currentUserId > 0 ? widget.currentUserId : null;
    _initUserIdAndLoad();
  }

  Future<void> _initUserIdAndLoad() async {
    if (_resolvedUserId == null || _resolvedUserId == 0) {
      try {
        final token = await AuthSessionService().getToken();
        if (token != null && token.isNotEmpty) {
          final me = await AuthApiService().getMe(token: token);
          if (mounted && me.success && me.data != null) {
            _resolvedUserId = int.tryParse(me.data?['id']?.toString() ?? '');
          }
        }
      } catch (_) {}
    }
    await _loadConversations();
  }

  Future<void> _loadConversations() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    final result = await _chatApiService.getConversations();
    if (!mounted) return;
    if (!result.success) {
      setState(() {
        _error = result.message;
        _conversations = [];
        _isLoading = false;
      });
      return;
    }

    final rawData = result.data;
    final items = <ChatConversation>[];
    if (rawData is List) {
      for (final element in rawData) {
        if (element is Map<String, dynamic>) {
          items.add(ChatConversation.fromJson(element));
        }
      }
    }

    setState(() {
      _conversations = items;
      _isLoading = false;
    });
  }

  void _openConversation(ChatConversation conversation) {
    final effectiveUserId = _resolvedUserId ?? widget.currentUserId;
    if (effectiveUserId == 0) return;

    Navigator.of(context)
        .push(MaterialPageRoute(
          builder: (_) => ChatDetailScreen(
            currentUserId: effectiveUserId,
            conversationId: conversation.conversationId,
            recipientId: conversation.partner.id,
            recipientName: conversation.partner.name,
            recipientAvatarUrl: conversation.partner.avatarUrl,
          ),
        ))
        .then((_) => _loadConversations());
  }

  Future<void> _doSearch(String query) async {
    if (query.trim().length < 2) {
      setState(() {
        _searchResults = [];
        _isSearchingUsers = false;
      });
      return;
    }
    setState(() => _isSearchingUsers = true);
    final result = await _chatApiService.searchUsers(query.trim());
    final items = <Map<String, dynamic>>[];
    if (result.success && result.data is List) {
      for (final item in result.data) {
        if (item is Map<String, dynamic>) items.add(item);
      }
    }
    if (!mounted) return;
    setState(() {
      _searchResults = items;
      _isSearchingUsers = false;
    });
  }

  void _openNewConversation(int recipientId, String recipientName, String? avatarUrl) {
    final effectiveUserId = _resolvedUserId ?? widget.currentUserId;
    if (effectiveUserId == 0) return;

    Navigator.of(context)
        .push(MaterialPageRoute(
          builder: (_) => ChatDetailScreen(
            currentUserId: effectiveUserId,
            conversationId: null,
            recipientId: recipientId,
            recipientName: recipientName,
            recipientAvatarUrl: avatarUrl,
          ),
        ))
        .then((_) => _loadConversations());
  }

  Widget _buildHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            if (widget.onBack != null)
              IconButton(
                icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.black87),
                onPressed: widget.onBack,
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Tin nhắn',
                    style: GoogleFonts.beVietnamPro(
                      color: Colors.black87,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Trò chuyện & hẹn nhận đồ LắcKy',
                    style: GoogleFonts.beVietnamPro(
                      color: Colors.grey.shade600,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _searchController,
          style: GoogleFonts.beVietnamPro(color: Colors.black87, fontSize: 14),
          decoration: InputDecoration(
            hintText: 'Tìm kiếm người dùng hoặc người cho đồ...',
            hintStyle: GoogleFonts.beVietnamPro(color: Colors.black38, fontSize: 13.5),
            prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF0F766E), size: 22),
            suffixIcon: _searchController.text.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.clear_rounded, size: 18, color: Colors.grey),
                    onPressed: () {
                      _searchController.clear();
                      _doSearch('');
                    },
                  )
                : null,
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: Colors.grey.shade200),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: Colors.grey.shade200),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: const BorderSide(color: Color(0xFF0F766E), width: 1.5),
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          onChanged: (val) => _doSearch(val),
        ),
      ],
    );
  }

  Widget _buildBody() {
    if (_searchController.text.trim().isNotEmpty) {
      if (_isSearchingUsers) {
        return const Center(child: CircularProgressIndicator(color: Color(0xFF0F766E)));
      }
      if (_searchResults.isEmpty) {
        return Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.person_search_rounded, size: 54, color: Colors.grey.shade300),
              const SizedBox(height: 10),
              Text(
                'Không tìm thấy người dùng phù hợp',
                style: GoogleFonts.beVietnamPro(color: Colors.grey.shade600, fontSize: 13.5),
              ),
            ],
          ),
        );
      }
      return ListView.separated(
        itemCount: _searchResults.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (_, i) {
          final user = _searchResults[i];
          final userId = int.tryParse(user['id']?.toString() ?? '') ?? 0;
          final name = user['name']?.toString() ?? 'Người dùng';
          final avatarUrl = user['avatar_url']?.toString();
          return Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              leading: CircleAvatar(
                radius: 22,
                backgroundColor: const Color(0xFFE6F4EA),
                backgroundImage: avatarUrl != null && avatarUrl.isNotEmpty ? NetworkImage(avatarUrl) : null,
                child: avatarUrl == null || avatarUrl.isEmpty
                    ? Text(
                        name.isNotEmpty ? name[0].toUpperCase() : 'U',
                        style: GoogleFonts.beVietnamPro(color: const Color(0xFF0F766E), fontWeight: FontWeight.bold),
                      )
                    : null,
              ),
              title: Text(name, style: GoogleFonts.beVietnamPro(color: Colors.black87, fontWeight: FontWeight.w600, fontSize: 14.5)),
              trailing: const Icon(Icons.chat_bubble_outline_rounded, color: Color(0xFF0F766E), size: 20),
              onTap: () {
                FocusScope.of(context).unfocus();
                _searchController.clear();
                _openNewConversation(userId, name, avatarUrl);
              },
            ),
          );
        },
      );
    }

    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: Color(0xFF0F766E)));
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.wifi_off_rounded, size: 48, color: Colors.grey.shade400),
              const SizedBox(height: 12),
              Text(
                _error!,
                style: GoogleFonts.beVietnamPro(color: Colors.grey.shade700, fontSize: 13.5),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: _loadConversations,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text('Thử lại', style: GoogleFonts.beVietnamPro(fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0F766E),
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_conversations.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: const BoxDecoration(
                  color: Color(0xFFE6F4EA),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.chat_bubble_outline_rounded, size: 36, color: Color(0xFF0F766E)),
              ),
              const SizedBox(height: 16),
              Text(
                'Chưa có cuộc trò chuyện nào',
                style: GoogleFonts.beVietnamPro(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.black87),
              ),
              const SizedBox(height: 6),
              Text(
                'Khi bạn bấm "Gửi yêu cầu nhận" trên bất kỳ món đồ nào, cuộc trò chuyện và tiến trình giao dịch sẽ xuất hiện tại đây.',
                style: GoogleFonts.beVietnamPro(color: Colors.grey.shade600, fontSize: 13, height: 1.4),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      color: const Color(0xFF0F766E),
      onRefresh: _loadConversations,
      child: ListView.separated(
        itemCount: _conversations.length,
        separatorBuilder: (context, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final conversation = _conversations[index];
          final hasUnread = conversation.unreadCount > 0;

          return InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => _openConversation(conversation),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: hasUnread ? const Color(0xFFF0FDF4) : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: hasUnread ? const Color(0xFF86EFAC) : Colors.grey.shade200,
                  width: hasUnread ? 1.2 : 1.0,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.03),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  // Avatar
                  CircleAvatar(
                    radius: 26,
                    backgroundColor: const Color(0xFFE6F4EA),
                    backgroundImage: conversation.partner.avatarUrl != null && conversation.partner.avatarUrl!.isNotEmpty
                        ? NetworkImage(conversation.partner.avatarUrl!)
                        : null,
                    child: conversation.partner.avatarUrl == null || conversation.partner.avatarUrl!.isEmpty
                        ? Text(
                            conversation.partner.name.isEmpty
                                ? 'U'
                                : conversation.partner.name[0].toUpperCase(),
                            style: GoogleFonts.beVietnamPro(
                              color: const Color(0xFF0F766E),
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          )
                        : null,
                  ),
                  const SizedBox(width: 12),

                  // Nội dung tin nhắn
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                conversation.partner.name,
                                style: GoogleFonts.beVietnamPro(
                                  color: Colors.black87,
                                  fontWeight: hasUnread ? FontWeight.bold : FontWeight.w600,
                                  fontSize: 15,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              _formatDate(conversation.lastMessageTime),
                              style: GoogleFonts.beVietnamPro(
                                color: hasUnread ? const Color(0xFF0F766E) : Colors.grey.shade500,
                                fontSize: 11.5,
                                fontWeight: hasUnread ? FontWeight.bold : FontWeight.normal,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Text(
                          ChatConversation.formatLastMessage(conversation.lastMessage).isNotEmpty
                              ? ChatConversation.formatLastMessage(conversation.lastMessage)
                              : 'Bắt đầu cuộc trò chuyện...',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.beVietnamPro(
                            color: hasUnread ? Colors.black87 : Colors.grey.shade600,
                            fontWeight: hasUnread ? FontWeight.w600 : FontWeight.normal,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),

                  // Huy hiệu chưa đọc
                  if (hasUnread)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F766E),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        conversation.unreadCount > 99 ? '99+' : conversation.unreadCount.toString(),
                        style: GoogleFonts.beVietnamPro(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    )
                  else
                    Icon(Icons.chevron_right_rounded, color: Colors.grey.shade400, size: 20),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Scaffold(
      backgroundColor: const Color(0xFFF9FAFB),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Column(
            children: [
              _buildHeader(),
              const SizedBox(height: 14),
              Expanded(child: _buildBody()),
            ],
          ),
        ),
      ),
    );
  }
}
