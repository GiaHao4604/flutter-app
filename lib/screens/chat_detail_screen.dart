import 'dart:async';
import 'dart:io';
import 'dart:ui';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_application_1/models/chat_models.dart';
import 'package:flutter_application_1/services/chat_api_service.dart';
import 'package:flutter_application_1/services/post_api_service.dart';
import 'package:flutter_application_1/services/auth_api_service.dart';
import 'package:flutter_application_1/services/auth_session_service.dart';
import 'package:flutter_application_1/services/socket_service.dart';
import 'package:flutter_application_1/services/transaction_api_service.dart';
import 'package:flutter_application_1/services/location_service.dart';
import 'package:flutter_application_1/services/in_app_notification_service.dart';
import 'package:flutter_application_1/screens/transaction_status_screen.dart';
import 'package:flutter_application_1/widgets/app_toast.dart';
import 'package:flutter_application_1/utils/phone_dialer.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:convert';

class ChatDetailScreen extends StatefulWidget {
  const ChatDetailScreen({
    super.key,
    required this.currentUserId,
    this.conversationId,
    required this.recipientId,
    required this.recipientName,
    this.recipientAvatarUrl,
    this.initialMessage,
    this.sharedPostId,
  });

  final int currentUserId;
  final int? conversationId;
  final int recipientId;
  final String recipientName;
  final String? recipientAvatarUrl;
  final String? initialMessage;
  final int? sharedPostId;

  @override
  State<ChatDetailScreen> createState() => _ChatDetailScreenState();
}

class _ChatDetailScreenState extends State<ChatDetailScreen> {
  final ChatApiService _apiService = ChatApiService();
  final SocketService _socketService = SocketService();
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _focusNode = FocusNode();

  List<ChatMessage> _messages = [];
  bool _isLoading = true;
  bool _isTyping = false;
  String _statusText = 'Offline';
  int? _conversationId;
  StreamSubscription<Map<String, dynamic>>? _messageSub;
  StreamSubscription<Map<String, dynamic>>? _typingSub;
  StreamSubscription<Map<String, dynamic>>? _presenceSub;
  StreamSubscription<Map<String, dynamic>>? _messageDeletedSub;
  ChatMessage? _replyingToMessage;
  int? _expandedTimeMessageId;
  final TransactionApiService _transactionService = TransactionApiService();
  Map<String, dynamic>? _activeTransaction;

  @override
  void initState() {
    super.initState();
    _conversationId = widget.conversationId;
    if (_conversationId != null) {
      InAppNotificationService.activeConversationId = _conversationId;
    }
    if (widget.initialMessage != null && widget.initialMessage!.isNotEmpty) {
      _messageController.text = widget.initialMessage!;
    }
    _initializeChat();
    _loadTransaction();
    _messageController.addListener(_onTextChanged);
    // Auto-gửi bài viết chia sẻ ngay khi mở chat
    if (widget.sharedPostId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _sendMessage(sharedPostId: widget.sharedPostId);
      });
    }
  }

  Future<void> _loadTransaction() async {
    try {
      // 1. Thử lấy theo widget.sharedPostId nếu người dùng vừa bấm từ chi tiết món đồ
      if (widget.sharedPostId != null && widget.sharedPostId! > 0) {
        final res = await _transactionService.getTransactionByItem(itemId: widget.sharedPostId!);
        if (mounted && res.success && res.data != null) {
          final status = res.data['status']?.toString();
          // Nếu đã có giao dịch đang hoạt động hoặc hoàn thành (chưa bị hủy), load ngay
          if (status != 'cancelled') {
            setState(() => _activeTransaction = Map<String, dynamic>.from(res.data));
            return;
          }
        }
        // Nếu chưa có giao dịch hoặc giao dịch cũ đã bị hủy (và người dùng mở chat để xin món này)
        if (mounted) {
          final reqRes = await _transactionService.requestTransaction(itemId: widget.sharedPostId!);
          if (mounted && reqRes.success && reqRes.data != null) {
            setState(() => _activeTransaction = Map<String, dynamic>.from(reqRes.data));
            return;
          } else if (res.success && res.data != null) {
            setState(() => _activeTransaction = Map<String, dynamic>.from(res.data));
            return;
          }
        }
      }

      // 2. Tìm itemId từ danh sách tin nhắn chat đã tải (duyệt từ tin nhắn MỚI NHẤT ngược về cũ)
      final msgWithPost = _messages.reversed.firstWhere(
        (m) => m.sharedPost != null && m.sharedPost!.id > 0,
        orElse: () => ChatMessage(
          id: -1,
          conversationId: 0,
          senderId: 0,
          isSeen: false,
          createdAt: DateTime.now(),
          isMe: false,
        ),
      );
      if (msgWithPost.id != -1 && msgWithPost.sharedPost != null) {
        final itemId = msgWithPost.sharedPost!.id;
        final res = await _transactionService.getTransactionByItem(itemId: itemId);
        if (mounted && res.success && res.data != null) {
          final status = res.data['status']?.toString();
          if (status == 'cancelled' && msgWithPost.isMe) {
            // Kiểm tra xem tin nhắn xin đồ này có diễn ra SAU tin nhắn hủy (nếu có) không
            final lastCancelIndex = _messages.lastIndexWhere(
              (m) => m.text != null && m.text!.startsWith('[TRANSACTION_CANCELLED]:') && (m.sharedPost?.id == itemId || m.text!.contains('"item_id":$itemId') || m.text!.contains('"item_id":"$itemId"'))
            );
            final msgIndex = _messages.indexOf(msgWithPost);
            if (msgIndex > lastCancelIndex) {
              // Người dùng gửi tin nhắn xin đồ sau khi hủy -> tự động tạo yêu cầu mới
              final reqRes = await _transactionService.requestTransaction(itemId: itemId);
              if (mounted && reqRes.success && reqRes.data != null) {
                setState(() => _activeTransaction = Map<String, dynamic>.from(reqRes.data));
                return;
              }
            }
          }
          setState(() => _activeTransaction = Map<String, dynamic>.from(res.data));
          return;
        } else if (mounted && msgWithPost.isMe) {
          // Chưa có giao dịch nào cho món đồ này nhưng người dùng đã gửi tin nhắn xin đồ
          final reqRes = await _transactionService.requestTransaction(itemId: itemId);
          if (mounted && reqRes.success && reqRes.data != null) {
            setState(() => _activeTransaction = Map<String, dynamic>.from(reqRes.data));
            return;
          }
        }
      }

      // 3. Tìm giao dịch đang hoạt động giữa 2 người (đối tác)
      final partnerRes = await _transactionService.getTransactionWithPartner(partnerId: widget.recipientId);
      if (mounted && partnerRes.success && partnerRes.data != null) {
        setState(() => _activeTransaction = Map<String, dynamic>.from(partnerRes.data));
      }
    } catch (e) {
      debugPrint('Lỗi tải giao dịch chat: $e');
    }
  }

  @override
  void dispose() {
    InAppNotificationService.activeConversationId = null;
    _messageSub?.cancel();
    _typingSub?.cancel();
    _presenceSub?.cancel();
    _messageDeletedSub?.cancel();
    _messageController.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _initializeChat() async {
    // 1. Dò tìm cuộc hội thoại cũ nếu conversationId là null, sau đó load tin nhắn qua REST API
    try {
      if (_conversationId == null) {
        final conversationsResult = await _apiService.getConversations();
        if (conversationsResult.success && conversationsResult.data is List) {
          for (final item in conversationsResult.data) {
            if (item is Map<String, dynamic>) {
              final conversation = ChatConversation.fromJson(item);
              if (conversation.partner.id == widget.recipientId) {
                _conversationId = conversation.conversationId;
                InAppNotificationService.activeConversationId = _conversationId;
                break;
              }
            }
          }
        }
      }

      if (_conversationId != null) {
        await _loadMessages();
        await _markSeen();
      } else {
        setState(() {
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Lỗi tải API chat ban đầu: $e');
      setState(() {
        _isLoading = false;
      });
    }

    // 2. Kết nối Socket trong background (không chặn việc tải tin nhắn API)
    try {
      await _socketService.connect();
      if (_conversationId != null) {
        await _socketService.joinConversation(_conversationId!);
      }
      await _socketService.checkPresence(widget.recipientId);
    } catch (e) {
      debugPrint('Kết nối Socket.io thất bại: $e');
    }

    // 3. Đăng ký lắng nghe các sự kiện WebSocket
    _messageSub = _socketService.onNewMessage.listen((event) {
      final payload = event['message'];
      if (payload is Map<String, dynamic>) {
        final message = ChatMessage.fromJson(payload, widget.currentUserId);
        if (message.conversationId == _conversationId) {
          final alreadyExists = _messages.any((m) => m.id == message.id);
          if (!alreadyExists) {
            setState(() {
              if (message.isMe) {
                final tempIndex = _messages.indexWhere((m) => 
                  m.isMe && 
                  m.status == 'sending' && 
                  m.text == message.text && 
                  m.imageUrl == message.imageUrl &&
                  m.replyTo?.id == message.replyTo?.id
                );
                if (tempIndex != -1) {
                  _messages.removeAt(tempIndex);
                }
              }
              _messages.add(message);
            });
            _scrollToBottom();
            if ((message.sharedPost != null && message.sharedPost!.id > 0) || _isSpecialCard(message)) {
              _loadTransaction();
            }
          }
          if (!message.isMe) {
            _markSeen();
          }
        }
      }
    });

    _typingSub = _socketService.onTyping.listen((event) {
      final conversationId = int.tryParse(event['conversation_id']?.toString() ?? '') ?? 0;
      final isTyping = event['is_typing'] == true;
      if (conversationId == _conversationId) {
        setState(() {
          _isTyping = isTyping;
        });
      }
    });

    _presenceSub = _socketService.onPresence.listen((event) {
      final eventUserId = int.tryParse(event['userId']?.toString() ?? '');
      if (eventUserId == widget.recipientId) {
        final isOnline = event['online'] == true;
        if (isOnline) {
          setState(() {
            _statusText = 'Đang hoạt động';
          });
        } else {
          final lastSeen = event['last_seen_at'];
          if (lastSeen != null) {
            try {
              final dt = DateTime.parse(lastSeen.toString());
              final diff = DateTime.now().difference(dt);
              if (diff.inMinutes < 1) {
                setState(() => _statusText = 'Vừa truy cập');
              } else if (diff.inMinutes < 60) {
                setState(() => _statusText = 'Hoạt động ${diff.inMinutes}p trước');
              } else if (diff.inHours < 24) {
                setState(() => _statusText = 'Hoạt động ${diff.inHours}h trước');
              } else {
                setState(() => _statusText = 'Offline');
              }
            } catch (_) {
              setState(() => _statusText = 'Offline');
            }
          } else {
            setState(() => _statusText = 'Offline');
          }
        }
      }
    });

    _messageDeletedSub = _socketService.onMessageDeleted.listen((event) {
      final messageId = int.tryParse(event['message_id']?.toString() ?? '') ?? 0;
      if (messageId > 0) {
        setState(() {
          final index = _messages.indexWhere((m) => m.id == messageId);
          if (index != -1) {
            final old = _messages[index];
            _messages[index] = ChatMessage(
              id: old.id,
              conversationId: old.conversationId,
              senderId: old.senderId,
              text: null,
              imageUrl: null,
              sharedPost: null,
              isSeen: old.isSeen,
              createdAt: old.createdAt,
              isMe: old.isMe,
              status: old.status,
              isDeleted: true,
              replyTo: old.replyTo,
            );
          }
        });
      }
    });
  }

  Future<void> _loadMessages() async {
    if (_conversationId == null) return;
    setState(() => _isLoading = true);
    final result = await _apiService.getMessages(_conversationId!);
    if (!mounted) return;
    if (result.success && result.data is List) {
      setState(() {
        _messages = (result.data as List)
            .whereType<Map<String, dynamic>>()
            .map((item) => ChatMessage.fromJson(item, widget.currentUserId))
            .toList();
        _isLoading = false;
      });
      _scrollToBottom(immediate: true);
    } else {
      setState(() => _isLoading = false);
    }
    await _loadTransaction(); // Tự động nhận diện món đồ và cập nhật banner giao dịch
    _scrollToBottom(immediate: true);
  }

  Future<void> _markSeen() async {
    if (_conversationId == null) return;
    await _apiService.markMessagesSeen(_conversationId!);
  }

  void _scrollToBottom({bool immediate = false}) {
    void doScroll() {
      if (!mounted || !_scrollController.hasClients) return;
      final target = _scrollController.position.maxScrollExtent;
      if (immediate) {
        _scrollController.jumpTo(target);
      } else {
        _scrollController.animateTo(
          target,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      doScroll();
      Future.delayed(const Duration(milliseconds: 120), () {
        WidgetsBinding.instance.addPostFrameCallback((_) => doScroll());
      });
    });
  }

  void _onTextChanged() {
    if (_conversationId != null) {
      // ignore: unawaited_futures
      try {
        _socketService.sendTyping(_conversationId!, _messageController.text.isNotEmpty);
      } catch (e) {
        debugPrint('Lỗi gửi sự kiện typing qua socket: $e');
      }
    }
  }

  Future<void> _sendMessage({String? customText, String? imageUrl, int? sharedPostId, bool includeText = true}) async {
    final text = customText ?? (includeText ? _messageController.text.trim() : '');
    if (text.isEmpty && (imageUrl == null || imageUrl.isEmpty) && sharedPostId == null) return;

    final currentReplyTo = _replyingToMessage;
    final tempId = DateTime.now().millisecondsSinceEpoch;
    final tempMessage = ChatMessage(
      id: tempId,
      conversationId: _conversationId ?? 0,
      senderId: widget.currentUserId,
      text: text.isNotEmpty ? text : null,
      imageUrl: imageUrl,
      isSeen: false,
      createdAt: DateTime.now(),
      isMe: true,
      status: 'sending',
      replyTo: currentReplyTo != null ? ReplyToMessage(
        id: currentReplyTo.id, 
        text: currentReplyTo.previewText, 
        senderName: currentReplyTo.isMe ? 'Bạn' : widget.recipientName,
      ) : null,
    );

    setState(() {
      _messages.add(tempMessage);
      if (includeText) {
        _replyingToMessage = null;
      }
    });
    if (includeText) {
      _messageController.clear();
    }
    _scrollToBottom();

    final result = await _apiService.sendMessage(
      conversationId: _conversationId,
      recipientId: widget.recipientId,
      message: text.isNotEmpty ? text : null,
      imageUrl: imageUrl,
      sharedPostId: sharedPostId,
      replyToId: currentReplyTo?.id,
    );

    if (!mounted) return;
    if (!result.success) {
      setState(() {
        final index = _messages.indexWhere((m) => m.id == tempId);
        if (index != -1) {
          _messages[index] = ChatMessage(
            id: tempId,
            conversationId: tempMessage.conversationId,
            senderId: tempMessage.senderId,
            text: tempMessage.text,
            imageUrl: tempMessage.imageUrl,
            isSeen: tempMessage.isSeen,
            createdAt: tempMessage.createdAt,
            isMe: tempMessage.isMe,
            status: 'failed',
          );
        }
      });
      return;
    }

    final data = result.data;
    if (data is Map<String, dynamic>) {
      final conversationId = int.tryParse(data['conversation_id']?.toString() ?? '') ?? 0;
      if (conversationId > 0 && _conversationId == null) {
        _conversationId = conversationId;
        // ignore: unawaited_futures
        try {
          _socketService.joinConversation(conversationId);
        } catch (e) {
          debugPrint('Lỗi join room socket khi gửi tin nhắn đầu tiên: $e');
        }
      }
      final messageData = (data['message'] is Map<String, dynamic>)
          ? data['message']
          : (data is Map<String, dynamic> ? data : null);
      if (messageData is Map<String, dynamic>) {
        final message = ChatMessage.fromJson(messageData, widget.currentUserId);
        setState(() {
          _messages.removeWhere((m) => m.id == tempId);
          final alreadyExists = _messages.any((m) => m.id == message.id);
          if (!alreadyExists) {
            _messages.add(message);
          }
        });
        _scrollToBottom();
        if (sharedPostId != null && sharedPostId > 0) {
          _loadTransaction();
        }
      }
    }
  }

  Future<void> _pickImage() async {
    FocusScope.of(context).unfocus();
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery, imageQuality: 70);
    if (picked == null) return;
    final file = File(picked.path);
    final uploadResult = await _apiService.uploadImage(file);
    if (!mounted) return;
    if (!uploadResult.success) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(uploadResult.message)));
      return;
    }
    final data = uploadResult.data;
    String? imageUrl = (data?['image_url'] ?? data?['imageUrl'])?.toString();
    if (imageUrl == null && data?['data'] is Map) {
      final innerData = data!['data'] as Map;
      imageUrl = (innerData['image_url'] ?? innerData['imageUrl'])?.toString();
    }
    
    if (imageUrl != null && imageUrl.isNotEmpty) {
      await _sendMessage(imageUrl: imageUrl, includeText: false);
    }
  }

  void _showEmojiSheet() {
    FocusScope.of(context).unfocus();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      builder: (_) {
        final emojis = ['😀', '😍', '😘', '😁', '😂', '🥰', '🤔', '🙏', '🔥', '❤️'];
        return SizedBox(
          height: 180,
          child: GridView.count(
            crossAxisCount: 5,
            padding: const EdgeInsets.all(16),
            children: emojis.map((emoji) {
              return GestureDetector(
                onTap: () {
                  Navigator.pop(context);
                  _messageController.text = '${_messageController.text}$emoji';
                  _messageController.selection = TextSelection.fromPosition(
                    TextPosition(offset: _messageController.text.length),
                  );
                },
                child: Center(
                  child: Text(
                    emoji,
                    style: const TextStyle(fontSize: 30),
                  ),
                ),
              );
            }).toList(),
          ),
        );
      },
    );
  }

  Widget _buildContextMenuItem({
    required String title, 
    required IconData icon, 
    required VoidCallback onTap, 
    bool isDestructive = false
  }) {
    final color = isDestructive ? const Color(0xFFFF3B30) : Colors.black87;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(title, style: GoogleFonts.beVietnamPro(color: color, fontSize: 17)),
            Icon(icon, color: color, size: 22),
          ],
        ),
      ),
    );
  }

  void _showOverlayMenu(ChatMessage message, Rect rect, Widget bubbleWidget) {
    if (message.isDeleted) return;

    Navigator.of(context).push(PageRouteBuilder(
      opaque: false,
      barrierDismissible: true,
      barrierColor: Colors.transparent,
      pageBuilder: (overlayContext, animation, secondaryAnimation) {
        final screenHeight = MediaQuery.of(context).size.height;
        final screenWidth = MediaQuery.of(context).size.width;
        // Chiều cao menu ước tính khoảng 110px
        final showAbove = rect.bottom > screenHeight - 150;

        return FadeTransition(
          opacity: animation,
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: Stack(
              children: [
                // 1. Lớp nền làm mờ (Blur)
                Positioned.fill(
                  child: GestureDetector(
                    onTap: () {
                      Navigator.pop(overlayContext);
                      _focusNode.unfocus();
                    },
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                      child: Container(color: Colors.black.withValues(alpha: 0.3)),
                    ),
                  ),
                ),
                // 2. Bong bóng chat bật ra nguyên vị trí
                Positioned(
                  top: rect.top,
                  left: rect.left,
                  width: rect.width,
                  child: Material(
                    color: Colors.transparent,
                    child: bubbleWidget,
                  ),
                ),
                // 3. Menu tuỳ chọn
                Positioned(
                  top: showAbove ? null : rect.bottom + 8,
                  bottom: showAbove ? screenHeight - rect.top + 8 : null,
                  left: message.isMe ? null : rect.left,
                  right: message.isMe ? screenWidth - rect.right : null,
                  child: Material(
                    color: Colors.transparent,
                    child: Container(
                      width: 250,
                      decoration: BoxDecoration(
                        color: Colors.black87,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _buildContextMenuItem(
                            title: 'Trả lời',
                            icon: Icons.reply_rounded,
                            onTap: () {
                              Navigator.pop(overlayContext);
                              setState(() {
                                _replyingToMessage = message;
                              });
                              _focusNode.requestFocus();
                            },
                          ),
                          if (message.isMe) ...[
                            const Divider(height: 1, color: Colors.black12),
                            _buildContextMenuItem(
                              title: 'Xóa',
                              icon: Icons.delete_outline_rounded,
                              isDestructive: true,
                              onTap: () async {
                                Navigator.pop(overlayContext);
                                _focusNode.unfocus();
                                final res = await _apiService.deleteMessage(message.id);
                                if (res.success) {
                                  setState(() {
                                    final index = _messages.indexWhere((m) => m.id == message.id);
                                    if (index != -1) {
                                      final old = _messages[index];
                                      _messages[index] = ChatMessage(
                                        id: old.id,
                                        conversationId: old.conversationId,
                                        senderId: old.senderId,
                                        text: null,
                                        imageUrl: null,
                                        sharedPost: null,
                                        isSeen: old.isSeen,
                                        createdAt: old.createdAt,
                                        isMe: old.isMe,
                                        status: old.status,
                                        isDeleted: true,
                                        replyTo: old.replyTo,
                                      );
                                    }
                                  });
                                } else {
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res.message)));
                                  }
                                }
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ));
  }

  bool _isSpecialCard(ChatMessage m) {
    if (m.isDeleted || m.text == null) return false;
    final t = m.text!;
    return t.startsWith('[APPOINTMENT_CARD]:') ||
        t.startsWith('[LOCATION_CARD]:') ||
        t.startsWith('[TRANSACTION_CANCELLED]:');
  }

  bool _isMessageVisible(ChatMessage m) {
    if (m.isDeleted) return true;
    if (_isSpecialCard(m)) return true;
    final hasText = m.text != null && m.text!.isNotEmpty;
    final hasImage = m.imageUrl != null && m.imageUrl!.isNotEmpty;
    final hasReply = m.replyTo != null;
    return hasText || hasImage || hasReply;
  }

  ChatMessage? _findPreviousVisible(int index) {
    for (int i = index - 1; i >= 0; i--) {
      if (_isMessageVisible(_messages[i])) return _messages[i];
    }
    return null;
  }

  ChatMessage? _findNextVisible(int index) {
    for (int i = index + 1; i < _messages.length; i++) {
      if (_isMessageVisible(_messages[i])) return _messages[i];
    }
    return null;
  }

  bool _isSameDay(DateTime a, DateTime b) {
    final la = a.toLocal();
    final lb = b.toLocal();
    return la.year == lb.year && la.month == lb.month && la.day == lb.day;
  }

  String _formatShortTime(DateTime dateTime) {
    final local = dateTime.toLocal();
    final h = local.hour.toString().padLeft(2, '0');
    final m = local.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  String _formatCenterTimeLabel(DateTime dateTime, {required bool includeDate}) {
    final local = dateTime.toLocal();
    final timeStr = _formatShortTime(local);
    if (!includeDate) return timeStr;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final msgDay = DateTime(local.year, local.month, local.day);
    final diffDays = today.difference(msgDay).inDays;

    if (diffDays == 0) {
      return 'Hôm nay, $timeStr';
    } else if (diffDays == 1) {
      return 'Hôm qua, $timeStr';
    } else {
      return '${local.day} thg ${local.month}, $timeStr';
    }
  }

  Widget _buildCenterTimeSeparator(String label) {
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 10),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.grey.shade200.withValues(alpha: 0.75),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            label,
            style: GoogleFonts.beVietnamPro(
              color: Colors.grey.shade600,
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBubble(int index) {
    final message = _messages[index];
    if (!_isMessageVisible(message)) {
      return const SizedBox.shrink();
    }

    final prevMsg = _findPreviousVisible(index);
    final nextMsg = _findNextVisible(index);

    // Hiển thị mốc thời gian căn giữa khi là tin đầu tiên, sang ngày mới, hoặc cách tin trước > 15 phút
    String? centerTimeLabel;
    if (prevMsg == null || !_isSameDay(prevMsg.createdAt, message.createdAt)) {
      centerTimeLabel = _formatCenterTimeLabel(message.createdAt, includeDate: true);
    } else if (message.createdAt.difference(prevMsg.createdAt).inMinutes.abs() >= 15) {
      centerTimeLabel = _formatCenterTimeLabel(message.createdAt, includeDate: false);
    }

    if (!message.isDeleted && message.text != null && message.text!.startsWith('[APPOINTMENT_CARD]:')) {
      int? currentTransId;
      try {
        final parsed = jsonDecode(message.text!.replaceFirst('[APPOINTMENT_CARD]:', ''));
        currentTransId = int.tryParse(parsed['transaction_id']?.toString() ?? '');
      } catch (_) {}
      if (currentTransId != null && currentTransId > 0) {
        final hasNewerAppointment = _messages.skip(index + 1).any((m) {
          if (m.isDeleted || m.text == null || !m.text!.startsWith('[APPOINTMENT_CARD]:')) return false;
          try {
            final p = jsonDecode(m.text!.replaceFirst('[APPOINTMENT_CARD]:', ''));
            return int.tryParse(p['transaction_id']?.toString() ?? '') == currentTransId;
          } catch (_) {
            return false;
          }
        });
        if (hasNewerAppointment) {
          return const SizedBox.shrink();
        }
      }
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (centerTimeLabel != null) _buildCenterTimeSeparator(centerTimeLabel),
          Center(child: _buildAppointmentCardBubble(message)),
        ],
      );
    }
    if (!message.isDeleted && message.text != null && message.text!.startsWith('[LOCATION_CARD]:')) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (centerTimeLabel != null) _buildCenterTimeSeparator(centerTimeLabel),
          _buildLocationCardBubble(message),
        ],
      );
    }
    if (!message.isDeleted && message.text != null && message.text!.startsWith('[TRANSACTION_CANCELLED]:')) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (centerTimeLabel != null) _buildCenterTimeSeparator(centerTimeLabel),
          Center(child: _buildTransactionCancelledBubble(message)),
        ],
      );
    }

    final isMe = message.isMe;
    final bubbleColor = message.isDeleted ? Colors.grey[300] : (isMe ? Colors.teal : Colors.white);
    final textColor = message.isDeleted ? Colors.black38 : (isMe ? Colors.white : Colors.black87);
    final isFailed = message.status == 'failed';
    final isLastMessage = nextMsg == null;

    final hasText = !message.isDeleted && message.text != null && message.text!.isNotEmpty;
    final hasImage = !message.isDeleted && message.imageUrl != null && message.imageUrl!.isNotEmpty;
    final hasReply = !message.isDeleted && message.replyTo != null;

    // Gom cụm với tin tiếp theo nếu cùng người gửi, cùng là tin thường, và cách nhau <= 5 phút
    final bool isGroupedWithNext = nextMsg != null &&
        !_isSpecialCard(nextMsg) &&
        nextMsg.isMe == isMe &&
        _isSameDay(message.createdAt, nextMsg.createdAt) &&
        nextMsg.createdAt.difference(message.createdAt).inMinutes.abs() <= 5;

    final bool isExpanded = _expandedTimeMessageId == message.id;
    final bool showMetaRow = !isGroupedWithNext || isExpanded || isFailed;

    final bubbleContent = Column(
      crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
              if (hasReply) ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 4, left: 8, right: 8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.reply_rounded, color: Colors.black54, size: 14),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          isMe 
                            ? 'Bạn đã trả lời ${message.replyTo!.senderName == 'Bạn' ? 'chính mình' : message.replyTo!.senderName}'
                            : '${widget.recipientName} đã trả lời ${message.replyTo!.senderName == widget.recipientName ? 'chính mình' : 'bạn'}',
                          style: GoogleFonts.beVietnamPro(color: Colors.black54, fontSize: 13),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  margin: const EdgeInsets.only(bottom: 2),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.grey[200],
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Text(
                    message.replyTo!.text,
                    style: GoogleFonts.manrope(color: Colors.black54, fontSize: 14),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            if (hasImage)
              Container(
                margin: const EdgeInsets.symmetric(vertical: 2),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.network(
                    PostApiService.resolveMediaUrl(message.imageUrl!),
                    fit: BoxFit.cover,
                    cacheWidth: 800,
                    loadingBuilder: (context, child, loadingProgress) {
                      if (loadingProgress == null) return child;
                      return Center(
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            value: loadingProgress.expectedTotalBytes != null
                                ? loadingProgress.cumulativeBytesLoaded / (loadingProgress.expectedTotalBytes ?? 1)
                                : null,
                            color: Colors.black87,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            if (hasText || message.isDeleted)
              Container(
                margin: const EdgeInsets.symmetric(vertical: 2),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: bubbleColor,
                  border: isFailed ? Border.all(color: Colors.redAccent, width: 1.5) : null,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  message.isDeleted ? 'Tin nhắn đã thu hồi' : message.text!,
                  style: GoogleFonts.manrope(
                    color: textColor, 
                    fontSize: 15, 
                    height: 1.4,
                    fontStyle: message.isDeleted ? FontStyle.italic : null,
                  ),
                ),
              ),
            if (showMetaRow) ...[
              const SizedBox(height: 3),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _formatShortTime(message.createdAt),
                      style: GoogleFonts.beVietnamPro(
                        color: Colors.grey.shade500,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (isFailed) ...[
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: () {
                          final failedText = message.text;
                          final failedImg = message.imageUrl;
                          final failedPostId = message.sharedPost?.id;
                          setState(() {
                            _messages.removeWhere((m) => m.id == message.id);
                          });
                          _sendMessage(customText: failedText, imageUrl: failedImg, sharedPostId: failedPostId, includeText: false);
                        },
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.refresh_rounded, size: 13, color: Colors.redAccent),
                            const SizedBox(width: 2),
                            Text(
                              'Gửi thất bại • Thử lại',
                              style: GoogleFonts.manrope(color: Colors.redAccent, fontSize: 11, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                    ] else if (isMe && isLastMessage && message.status != 'sending') ...[
                      const SizedBox(width: 6),
                      Text(
                        message.status == 'seen' || message.isSeen ? '• Đã xem' : '• Đã gửi',
                        style: GoogleFonts.beVietnamPro(color: Colors.grey.shade500, fontSize: 10.5),
                      ),
                    ],
                  ],
                ),
              ),
            ],
      ],
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (centerTimeLabel != null) _buildCenterTimeSeparator(centerTimeLabel),
        Padding(
          padding: EdgeInsets.only(bottom: isGroupedWithNext ? 2 : 10),
          child: Align(
            alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.72),
              child: Builder(
                builder: (context) {
                  return GestureDetector(
                    onTap: () {
                      setState(() {
                        _expandedTimeMessageId =
                            (_expandedTimeMessageId == message.id) ? null : message.id;
                      });
                    },
                    onLongPress: () {
                      if (message.isDeleted || isFailed || message.status == 'sending') return;
                      final renderBox = context.findRenderObject() as RenderBox?;
                      if (renderBox != null) {
                        final offset = renderBox.localToGlobal(Offset.zero);
                        final rect = offset & renderBox.size;
                        _showOverlayMenu(message, rect, bubbleContent);
                      }
                    },
                    child: bubbleContent,
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }



  String _formatTime(DateTime dateTime) {
    final localTime = dateTime.toLocal();
    final now = DateTime.now();

    final hours = localTime.hour.toString().padLeft(2, '0');
    final minutes = localTime.minute.toString().padLeft(2, '0');

    if (localTime.year == now.year && localTime.month == now.month && localTime.day == now.day) {
      return '$hours:$minutes';
    } else {
      return '$hours:$minutes, ${localTime.day} THG ${localTime.month}';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        titleSpacing: 0,
        title: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: Colors.grey[200],
              backgroundImage: widget.recipientAvatarUrl != null
                  ? NetworkImage(PostApiService.resolveMediaUrl(widget.recipientAvatarUrl!))
                  : null,
              child: widget.recipientAvatarUrl == null
                  ? Text(
                      widget.recipientName.isEmpty
                          ? 'U'
                          : widget.recipientName[0].toUpperCase(),
                      style: GoogleFonts.manrope(
                        color: Colors.black87,
                        fontWeight: FontWeight.w700,
                      ),
                    )
                  : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.recipientName,
                    style: GoogleFonts.manrope(fontWeight: FontWeight.w800),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      if (_statusText == 'Đang hoạt động' || _statusText == 'Online') ...[
                        Container(
                          width: 7,
                          height: 7,
                          decoration: const BoxDecoration(
                            color: Color(0xFF16A34A),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                      ],
                      Text(
                        _statusText,
                        style: GoogleFonts.manrope(
                          color: (_statusText == 'Đang hoạt động' || _statusText == 'Online') 
                              ? const Color(0xFF16A34A) 
                              : Colors.black54, 
                          fontSize: 12,
                          fontWeight: (_statusText == 'Đang hoạt động' || _statusText == 'Online') ? FontWeight.w600 : FontWeight.normal,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert_rounded, color: Colors.black87),
            color: Colors.white,
            elevation: 4,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            onSelected: (value) {
              if (value == 'delete') {
                _confirmDeleteConversation();
              } else if (value == 'report') {
                _showReportUserBottomSheet();
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem<String>(
                value: 'delete',
                child: Row(
                  children: [
                    const Icon(Icons.delete_outline_rounded, size: 20, color: Color(0xFFDC2626)),
                    const SizedBox(width: 10),
                    Text(
                      'Xóa tin nhắn',
                      style: GoogleFonts.beVietnamPro(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFFDC2626),
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuItem<String>(
                value: 'report',
                child: Row(
                  children: [
                    const Icon(Icons.flag_outlined, size: 20, color: Color(0xFFD97706)),
                    const SizedBox(width: 10),
                    Text(
                      'Báo cáo',
                      style: GoogleFonts.beVietnamPro(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.black87,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: Column(
          children: [
            if (_activeTransaction != null) _buildTransactionBanner(),
            Expanded(
              child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: Colors.teal))
                : Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    child: Column(
                      children: [
                        Expanded(
                          child: ListView.builder(
                            controller: _scrollController,
                            itemCount: _messages.length,
                            itemBuilder: (context, index) => _buildBubble(index),
                          ),
                        ),
                        if (_isTyping)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'Đang nhập...',
                                style: GoogleFonts.manrope(color: Colors.black54, fontSize: 13),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
          Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(
                top: BorderSide(color: Color(0xFFE5E7EB), width: 1),
              ),
            ),
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_replyingToMessage != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF3F4F6),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.reply, color: Colors.black54, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Đang trả lời ${_replyingToMessage!.isMe ? 'chính mình' : widget.recipientName}',
                                style: GoogleFonts.manrope(color: Colors.black87, fontWeight: FontWeight.bold, fontSize: 13),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _replyingToMessage!.previewText,
                                style: GoogleFonts.manrope(color: Colors.black54, fontSize: 13),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        GestureDetector(
                          onTap: () {
                            setState(() {
                              _replyingToMessage = null;
                            });
                          },
                          child: const Icon(Icons.close, color: Colors.black54, size: 20),
                        ),
                      ],
                    ),
                  ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 48),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF3F4F6),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: const Color(0xFFE5E7EB), width: 1),
                        ),
                        padding: const EdgeInsets.only(left: 16, right: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _messageController,
                                focusNode: _focusNode,
                                minLines: 1,
                                maxLines: 4,
                                style: GoogleFonts.beVietnamPro(
                                  color: Colors.black87,
                                  fontSize: 15,
                                ),
                                decoration: InputDecoration(
                                  hintText: 'Nhập tin nhắn...',
                                  hintStyle: GoogleFonts.beVietnamPro(
                                    color: Colors.grey.shade500,
                                    fontSize: 14.5,
                                  ),
                                  border: InputBorder.none,
                                  isDense: true,
                                  contentPadding: const EdgeInsets.symmetric(vertical: 13),
                                ),
                              ),
                            ),
                            IconButton(
                              onPressed: _showEmojiSheet,
                              padding: const EdgeInsets.all(6),
                              constraints: const BoxConstraints(),
                              icon: const Icon(
                                Icons.sentiment_satisfied_alt_rounded,
                                color: Color(0xFF0F766E),
                                size: 26,
                              ),
                              tooltip: 'Biểu tượng cảm xúc',
                            ),
                            const SizedBox(width: 4),
                            IconButton(
                              onPressed: _showShareLocationDialog,
                              padding: const EdgeInsets.all(6),
                              constraints: const BoxConstraints(),
                              icon: const Icon(
                                Icons.location_on_rounded,
                                color: Color(0xFF0F766E),
                                size: 26,
                              ),
                              tooltip: 'Chia sẻ vị trí điểm hẹn',
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: () => _sendMessage(),
                      child: Container(
                        height: 48,
                        width: 48,
                        decoration: const BoxDecoration(
                          color: Color(0xFF0F766E),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.send_rounded, color: Colors.white, size: 22),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          ],
        ),
      ),
    );
  }

  String _formatVnd(int amount) {
    final s = amount.abs().toString();
    final buffer = StringBuffer();
    var count = 0;
    for (int i = s.length - 1; i >= 0; i--) {
      buffer.write(s[i]);
      count++;
      if (count == 3 && i != 0) {
        buffer.write('.');
        count = 0;
      }
    }
    return buffer.toString().split('').reversed.join('');
  }

  Widget _buildTransactionBanner() {
    if (_activeTransaction == null) return const SizedBox.shrink();
    final t = _activeTransaction!;
    final status = (t['status'] ?? 'requested').toString().toLowerCase();
    final isGiver = widget.currentUserId == t['giver_id'];
    final itemTitle = t['item_title'] ?? 'Món đồ chia sẻ';
    final transId = int.tryParse(t['id']?.toString() ?? '') ?? 0;
    final itemImg = t['item_image_url']?.toString() ?? '';
    final category = t['category']?.toString() ?? 'Đồ dùng sẻ chia';
    final rawEstValue = t['ai_estimated_value'] ?? t['estimated_value'];
    int estAmount = 0;
    if (rawEstValue is int) {
      estAmount = rawEstValue;
    } else if (rawEstValue != null) {
      estAmount = int.tryParse(rawEstValue.toString()) ?? 0;
    }
    if (estAmount == 0) {
      estAmount = 3500000;
    }
    final formattedEstPrice = '${_formatVnd(estAmount)}đ';

    final isCompletedTx = status == 'completed';
    String statusBadge;
    Color statusBadgeColor;
    if (isCompletedTx) {
      statusBadge = '✨ Đã hoàn thành';
      statusBadgeColor = Colors.grey.shade600;
    } else if (status == 'confirmed' || status == 'delivering') {
      statusBadge = '🚚 Đang hẹn lấy';
      statusBadgeColor = const Color(0xFF0F766E);
    } else if (status == 'cancelled') {
      statusBadge = isGiver ? '❌ Đã hủy' : '❌ Từ chối';
      statusBadgeColor = const Color(0xFFDC2626);
    } else {
      statusBadge = isGiver ? '🎁 Chờ bạn đồng ý' : '⏳ Chờ người cho duyệt';
      statusBadgeColor = const Color(0xFFD97706);
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(14, 8, 14, 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isCompletedTx ? Colors.grey.shade100 : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isCompletedTx ? Colors.grey.shade300 : Colors.grey.shade200, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 1. Khối hiển thị thông tin đồ chuẩn Shopee (Ảnh trái - Thông tin phải)
          InkWell(
            onTap: () async {
              if (transId > 0) {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => TransactionStatusScreen(
                      transactionId: transId,
                      currentUserId: widget.currentUserId,
                    ),
                  ),
                );
                _loadTransaction();
              }
            },
            borderRadius: BorderRadius.circular(10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Ảnh thumbnail món đồ dạng vuông bo góc lớn chuẩn Shopee
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 74,
                    height: 74,
                    color: Colors.grey.shade100,
                    child: Stack(
                      children: [
                        if (itemImg.isNotEmpty)
                          Image.network(
                            PostApiService.resolveMediaUrl(itemImg),
                            width: 74,
                            height: 74,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Container(
                              width: 74,
                              height: 74,
                              color: const Color(0xFF0F766E).withValues(alpha: 0.1),
                              child: const Icon(Icons.inventory_2_outlined, size: 30, color: Color(0xFF0F766E)),
                            ),
                          )
                        else
                          Container(
                            width: 74,
                            height: 74,
                            color: const Color(0xFF0F766E).withValues(alpha: 0.1),
                            child: const Icon(Icons.inventory_2_outlined, size: 30, color: Color(0xFF0F766E)),
                          ),
                        Positioned(
                          bottom: 0,
                          left: 0,
                          right: 0,
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            color: Colors.black.withValues(alpha: 0.6),
                            child: Text(
                              'Quà tặng',
                              style: GoogleFonts.beVietnamPro(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),

                // Cột thông tin món đồ
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              itemTitle,
                              style: GoogleFonts.beVietnamPro(
                                fontSize: 14.5,
                                fontWeight: FontWeight.bold,
                                color: Colors.black87,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Tiến trình',
                                style: GoogleFonts.beVietnamPro(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF0F766E),
                                ),
                              ),
                              const SizedBox(width: 1),
                              const Icon(
                                Icons.chevron_right_rounded,
                                size: 15,
                                color: Color(0xFF0F766E),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        category,
                        style: GoogleFonts.beVietnamPro(fontSize: 12, color: Colors.grey.shade600),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 6),

                      // Dòng trạng thái & Giá tiền AI định giá
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: statusBadgeColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              statusBadge,
                              style: GoogleFonts.beVietnamPro(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: statusBadgeColor,
                              ),
                            ),
                          ),
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: 'AI định giá: ',
                                  style: GoogleFonts.beVietnamPro(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                    color: Colors.grey.shade600,
                                  ),
                                ),
                                TextSpan(
                                  text: formattedEstPrice,
                                  style: GoogleFonts.beVietnamPro(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFF0F766E),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 10),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          const SizedBox(height: 8),

          // 2. Nút hành động nổi bật ngang theo chuẩn Shopee (giữ màu sắc ứng dụng)
          _buildShopeeTransactionAction(isGiver, status, transId, itemTitle),
        ],
      ),
    );
  }

  Widget _buildShopeeTransactionAction(bool isGiver, String status, int transId, String itemTitle) {
    // 1. DÀNH CHO NGƯỜI CHO (GIVER)
    if (isGiver) {
      if (status == 'requested') {
        return SizedBox(
          width: double.infinity,
          height: 38,
          child: ElevatedButton.icon(
            onPressed: () {
              if (transId > 0) {
                _showConfirmGiftBottomSheet(transId, itemTitle);
              }
            },
            icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
            label: Text(
              'Đồng ý tặng cho bạn này',
              style: GoogleFonts.beVietnamPro(fontSize: 13, fontWeight: FontWeight.bold),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0F766E),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
        );
      }
      if (status == 'confirmed' || status == 'delivering') {
        return Row(
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F766E).withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '🚚 Đang giữ đồ để hẹn giao',
                  style: GoogleFonts.beVietnamPro(fontSize: 12, fontWeight: FontWeight.w600, color: const Color(0xFF0F766E)),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: () {
                if (transId > 0) {
                  _showConfirmGiftBottomSheet(
                    transId,
                    itemTitle,
                    isEditing: true,
                    currentAddress: _activeTransaction?['pickup_address']?.toString(),
                    currentPhone: _activeTransaction?['phone_number']?.toString(),
                    currentNote: _activeTransaction?['pickup_note']?.toString(),
                  );
                }
              },
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF0F766E),
                side: const BorderSide(color: Color(0xFF0F766E)),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: Text('Sửa hẹn', style: GoogleFonts.beVietnamPro(fontSize: 12, fontWeight: FontWeight.bold)),
            ),
            const SizedBox(width: 6),
            OutlinedButton(
              onPressed: () {
                if (transId > 0) {
                  _confirmCancelGift(transId, itemTitle);
                }
              },
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.redAccent,
                side: const BorderSide(color: Colors.redAccent),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: Text('Hủy chốt', style: GoogleFonts.beVietnamPro(fontSize: 12, fontWeight: FontWeight.bold)),
            ),
          ],
        );
      }
      if (status == 'completed') {
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0xFF16A34A).withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            '🎉 Món đồ đã được lan tỏa thành công',
            style: GoogleFonts.beVietnamPro(fontSize: 12.5, fontWeight: FontWeight.w600, color: const Color(0xFF16A34A)),
            textAlign: TextAlign.center,
          ),
        );
      }
    }

    // 2. DÀNH CHO NGƯỜI NHẬN (RECEIVER)
    if (!isGiver) {
      if (status == 'requested') {
        return Row(
          children: [
            Expanded(
              child: Text(
                '⏳ Đang chờ người cho phản hồi...',
                style: GoogleFonts.beVietnamPro(fontSize: 12, color: const Color(0xFFD97706), fontWeight: FontWeight.w600),
              ),
            ),
            OutlinedButton(
              onPressed: () {
                if (transId > 0) {
                  _confirmCancelRequest(transId, itemTitle);
                }
              },
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.redAccent,
                side: const BorderSide(color: Colors.redAccent),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: Text('Hủy yêu cầu', style: GoogleFonts.beVietnamPro(fontSize: 11.5, fontWeight: FontWeight.bold)),
            ),
          ],
        );
      }
      if (status == 'confirmed' || status == 'delivering') {
        return Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 38,
                child: ElevatedButton.icon(
                  onPressed: () {
                    if (transId > 0) {
                      _confirmReceivedItem(transId, itemTitle);
                    }
                  },
                  icon: const Icon(Icons.camera_alt_rounded, size: 18),
                  label: Text('Đã nhận đồ (Chụp ảnh)', style: GoogleFonts.beVietnamPro(fontSize: 13, fontWeight: FontWeight.bold)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF16A34A),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: () {
                if (transId > 0) {
                  _confirmCancelRequest(transId, itemTitle);
                }
              },
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.redAccent,
                side: const BorderSide(color: Colors.redAccent),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: Text('Hủy nhận', style: GoogleFonts.beVietnamPro(fontSize: 12, fontWeight: FontWeight.bold)),
            ),
          ],
        );
      }
      if (status == 'completed') {
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0xFF16A34A).withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            '✨ Bạn đã nhận món đồ này thành công',
            style: GoogleFonts.beVietnamPro(fontSize: 12.5, fontWeight: FontWeight.w600, color: const Color(0xFF16A34A)),
            textAlign: TextAlign.center,
          ),
        );
      }
      if (status == 'cancelled') {
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0xFFFEF2F2),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            '❌ Yêu cầu đã bị từ chối',
            style: GoogleFonts.beVietnamPro(fontSize: 12.5, fontWeight: FontWeight.w600, color: const Color(0xFFDC2626)),
            textAlign: TextAlign.center,
          ),
        );
      }
    }

    if (status == 'cancelled') {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFF3F4F6),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          '❌ Yêu cầu đã hủy / từ chối',
          style: GoogleFonts.beVietnamPro(fontSize: 12.5, fontWeight: FontWeight.w600, color: Colors.grey.shade700),
          textAlign: TextAlign.center,
        ),
      );
    }

    return const SizedBox.shrink();
  }

  Future<void> _confirmCancelRequest(int transId, String itemTitle) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.cancel_outlined, color: Colors.redAccent, size: 22),
            const SizedBox(width: 8),
            Text('Hủy yêu cầu xin đồ?', style: GoogleFonts.beVietnamPro(fontWeight: FontWeight.bold, fontSize: 16)),
          ],
        ),
        content: Text(
          'Bạn có chắc chắn muốn hủy yêu cầu xin món "$itemTitle" không?\n\nSau khi hủy, người cho có thể tặng món đồ này cho người khác.',
          style: GoogleFonts.beVietnamPro(fontSize: 13.5, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Giữ lại', style: GoogleFonts.beVietnamPro(color: Colors.grey.shade600)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: Text('Xác nhận hủy', style: GoogleFonts.beVietnamPro(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    AppToast.showInfo(context, 'Đang hủy yêu cầu xin đồ...', isLoading: true);
    final res = await _transactionService.cancelTransaction(transactionId: transId);

    if (mounted) {
      if (res.success) {
        AppToast.showSuccess(context, 'Đã hủy yêu cầu xin món đồ.');
        _loadTransaction();
        _loadMessages();
      } else {
        AppToast.showError(context, res.message);
      }
    }
  }

  Future<void> _confirmReceivedItem(int transId, String itemTitle) async {
    try {
      final picker = ImagePicker();
      XFile? picked;
      try {
        picked = await picker.pickImage(
          source: ImageSource.camera,
          maxWidth: 1280,
          maxHeight: 1280,
          imageQuality: 85,
        );
      } catch (_) {
        // Fallback sang thư viện nếu thiết bị không có camera phần cứng (vd máy tính bàn / web)
        picked = await picker.pickImage(
          source: ImageSource.gallery,
          maxWidth: 1280,
          maxHeight: 1280,
          imageQuality: 85,
        );
      }

      if (picked == null) {
        if (mounted) {
          AppToast.showInfo(context, 'Bạn chưa chụp ảnh xác nhận nhận đồ.');
        }
        return;
      }

      final bytes = await picked.readAsBytes();
      if (!mounted) return;

      // Hiển thị hộp thoại xem trước ảnh chụp thực tế để xác nhận
      final bool? proceed = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: const BoxDecoration(
                  color: Color(0xFFDCFCE7),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.camera_alt_rounded, color: Color(0xFF16A34A), size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Xác nhận nhận đồ',
                  style: GoogleFonts.beVietnamPro(fontSize: 16.5, fontWeight: FontWeight.bold, color: Colors.black87),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Món đồ: $itemTitle',
                style: GoogleFonts.beVietnamPro(fontSize: 14, fontWeight: FontWeight.w700, color: const Color(0xFF0F766E)),
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.memory(
                  bytes,
                  width: double.infinity,
                  height: 220,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Bức ảnh này sẽ được lưu làm bằng chứng xác minh nhận đồ và lưu vào Lịch kỷ niệm sẻ chia của bạn.',
                style: GoogleFonts.beVietnamPro(fontSize: 12, color: Colors.grey.shade600, height: 1.35),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('Chụp lại', style: GoogleFonts.beVietnamPro(color: Colors.grey.shade600, fontWeight: FontWeight.w600)),
            ),
            ElevatedButton.icon(
              onPressed: () => Navigator.pop(ctx, true),
              icon: const Icon(Icons.check_circle_rounded, size: 18),
              label: Text('Gửi xác nhận', style: GoogleFonts.beVietnamPro(fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF16A34A),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
      );

      if (proceed != true) {
        if (proceed == false && mounted) {
          // Bấm chụp lại -> Mở lại máy ảnh ngay
          _confirmReceivedItem(transId, itemTitle);
        }
        return;
      }

      if (!mounted) return;
      AppToast.showInfo(context, 'Đang gửi ảnh xác minh...', isLoading: true);

      final fileName = picked.name.isNotEmpty ? picked.name : 'proof_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final res = await _transactionService.completeTransaction(
        transactionId: transId,
        proofBytes: bytes,
        fileName: fileName,
      );

      if (!mounted) return;
      if (res.success) {
        AppToast.showSuccess(context, '🎉 Chúc mừng bạn đã nhận món đồ thành công! Kỷ niệm đã được lưu vào Lịch.');
        _loadTransaction();
        _loadMessages();
      } else {
        AppToast.showError(context, res.message);
      }
    } catch (e) {
      if (mounted) {
        AppToast.showError(context, 'Lỗi mở máy ảnh: $e');
      }
    }
  }

  Future<void> _confirmCancelGift(int transId, String itemTitle) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: Colors.redAccent, size: 22),
            const SizedBox(width: 8),
            Text('Hủy chốt tặng?', style: GoogleFonts.beVietnamPro(fontWeight: FontWeight.bold, fontSize: 16)),
          ],
        ),
        content: Text(
          'Bạn có chắc chắn muốn hủy chốt tặng món "$itemTitle" không?\n\nSau khi hủy, món đồ sẽ NGAY LẬP TỨC xuất hiện trở lại trên Bảng tin cho người khác nhận.',
          style: GoogleFonts.beVietnamPro(fontSize: 13.5, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Giữ lại', style: GoogleFonts.beVietnamPro(color: Colors.grey.shade600)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: Text('Hủy chốt & Mở lại bài', style: GoogleFonts.beVietnamPro(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    AppToast.showInfo(context, 'Đang hủy chốt và mở lại món đồ...', isLoading: true);
    final res = await _transactionService.cancelTransaction(transactionId: transId);

    if (mounted) {
      if (res.success) {
        AppToast.showSuccess(context, 'Đã hủy chốt tặng! Món đồ đã mở lại trên Bảng tin.');
        _loadTransaction();
        _loadMessages();
      } else {
        AppToast.showError(context, res.message);
      }
    }
  }

  Future<void> _showConfirmGiftBottomSheet(
    int transId,
    String itemTitle, {
    bool isEditing = false,
    String? currentAddress,
    String? currentPhone,
    String? currentNote,
    double? currentLat,
    double? currentLng,
  }) async {
    String initialPhone = currentPhone ?? (_activeTransaction?['phone_number']?.toString() ?? '');
    final String itemArea = (_activeTransaction?['location']?.toString() ?? '').trim();
    String initialStreet = '';
    String initialArea = itemArea;

    final rawAddress = (currentAddress != null && currentAddress.isNotEmpty)
        ? currentAddress
        : (_activeTransaction?['pickup_address']?.toString() ?? '').trim();

    if (rawAddress.isNotEmpty && rawAddress != 'Chưa cập nhật điểm hẹn') {
      if (itemArea.isNotEmpty && rawAddress.toLowerCase().endsWith(itemArea.toLowerCase())) {
        initialStreet = rawAddress
            .substring(0, rawAddress.length - itemArea.length)
            .replaceAll(RegExp(r'[, -]+$'), '')
            .trim();
        initialArea = itemArea;
      } else {
        initialStreet = rawAddress;
      }
    }

    if (!isEditing && (initialPhone.isEmpty || (initialStreet.isEmpty && initialArea.isEmpty))) {
      try {
        final token = await AuthSessionService().getToken();
        if (token != null) {
          final meRes = await AuthApiService().getMe(token: token);
          if (meRes.success && meRes.data != null) {
            if (initialPhone.isEmpty) {
              final profilePhone = meRes.data?['phone_number'] ?? meRes.data?['phone'];
              if (profilePhone != null && profilePhone.toString().isNotEmpty) {
                initialPhone = profilePhone.toString();
              }
            }
            if (initialStreet.isEmpty) {
              final profileAddress =
                  (meRes.data?['address'] ?? meRes.data?['current_address'] ?? '').toString().trim();
              if (profileAddress.isNotEmpty) {
                if (initialArea.isNotEmpty && profileAddress.toLowerCase().endsWith(initialArea.toLowerCase())) {
                  initialStreet = profileAddress
                      .substring(0, profileAddress.length - initialArea.length)
                      .replaceAll(RegExp(r'[, -]+$'), '')
                      .trim();
                } else {
                  initialStreet = profileAddress;
                }
              }
            }
          }
        }
      } catch (_) {}
    }

    if (!mounted) return;

    final streetController = TextEditingController(text: initialStreet);
    final areaController = TextEditingController(text: initialArea);
    final phoneController = TextEditingController(text: initialPhone);
    final noteController = TextEditingController(text: currentNote ?? '');
    double? pickedLat = currentLat;
    double? pickedLng = currentLng;
    bool isDetectingGps = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 14,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Thanh gạt modal
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.grey.shade300,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Tiêu đề + nút đóng
                    Row(
                      children: [
                        Text(
                          isEditing ? 'Chỉnh sửa thông tin hẹn' : 'Thông tin hẹn lấy đồ',
                          style: GoogleFonts.beVietnamPro(
                            fontSize: 16.5,
                            fontWeight: FontWeight.bold,
                            color: Colors.black87,
                          ),
                        ),
                        const Spacer(),
                        InkWell(
                          onTap: () => Navigator.pop(ctx),
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: Colors.grey.shade100,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(Icons.close_rounded, size: 18, color: Colors.grey.shade600),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // 1. Cụm thẻ Địa chỉ hẹn thông minh (Số nhà/đường + Khu vực tự điền)
                    Text(
                      'Điểm hẹn nhận đồ *',
                      style: GoogleFonts.beVietnamPro(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.black87),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.grey.shade200, width: 1.2),
                      ),
                      child: Column(
                        children: [
                          // Dòng 1: Số nhà, tên đường hoặc địa điểm cụ thể
                          TextField(
                            controller: streetController,
                            style: GoogleFonts.beVietnamPro(fontSize: 14),
                            onChanged: (_) {
                              if (pickedLat != null || pickedLng != null) {
                                pickedLat = null;
                                pickedLng = null;
                              }
                            },
                            decoration: InputDecoration(
                              hintText: 'Số nhà, tên đường (hoặc quán Cafe, điểm hẹn)...',
                              hintStyle: GoogleFonts.beVietnamPro(fontSize: 13, color: Colors.grey.shade400),
                              prefixIcon: const Icon(Icons.home_outlined, color: Color(0xFF0F766E), size: 20),
                              suffixIcon: isDetectingGps
                                  ? const Padding(
                                      padding: EdgeInsets.all(12),
                                      child: SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF0F766E)),
                                      ),
                                    )
                                  : TextButton.icon(
                                      onPressed: () async {
                                        setSheetState(() => isDetectingGps = true);
                                        final detected = await LocationService.detectDetailedAddress();
                                        if (!ctx.mounted) return;
                                        setSheetState(() {
                                          isDetectingGps = false;
                                          if (detected != null) {
                                            pickedLat = (detected['lat'] as num?)?.toDouble();
                                            pickedLng = (detected['lng'] as num?)?.toDouble();
                                            final street = (detected['street'] ?? '').toString().trim();
                                            final area = (detected['area'] ?? '').toString().trim();
                                            final full = (detected['fullAddress'] ?? '').toString().trim();
                                            if (street.isNotEmpty) {
                                              streetController.text = street;
                                            } else if (full.isNotEmpty) {
                                              streetController.text = full;
                                            }
                                            if (area.isNotEmpty) {
                                              areaController.text = area;
                                            }
                                          }
                                        });
                                        if (detected != null && mounted) {
                                          AppToast.showSuccess(context, 'Đã lấy GPS & cập nhật địa chỉ!');
                                        } else if (mounted) {
                                          AppToast.showWarning(context, 'Không lấy được GPS, vui lòng gõ thủ công.');
                                        }
                                      },
                                      icon: const Icon(Icons.my_location_rounded, size: 15, color: Color(0xFF0F766E)),
                                      label: Text(
                                        'GPS',
                                        style: GoogleFonts.beVietnamPro(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: const Color(0xFF0F766E),
                                        ),
                                      ),
                                      style: TextButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        minimumSize: Size.zero,
                                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                      ),
                                    ),
                              border: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            ),
                          ),

                          // Đường phân cách mờ nhẹ
                          Divider(height: 1, thickness: 1, color: Colors.grey.shade200, indent: 46, endIndent: 12),

                          // Dòng 2: Phường, Quận / TP (tự động điền theo bài đăng)
                          TextField(
                            controller: areaController,
                            style: GoogleFonts.beVietnamPro(fontSize: 13.5, color: Colors.black87),
                            decoration: InputDecoration(
                              hintText: 'Phường, Quận / TP...',
                              hintStyle: GoogleFonts.beVietnamPro(fontSize: 13, color: Colors.grey.shade400),
                              prefixIcon: const Icon(Icons.place_outlined, color: Color(0xFF0F766E), size: 20),
                              suffixIcon: Container(
                                margin: const EdgeInsets.only(right: 12),
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0F766E).withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  'Khu vực',
                                  style: GoogleFonts.beVietnamPro(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF0F766E),
                                  ),
                                ),
                              ),
                              suffixIconConstraints: const BoxConstraints(minHeight: 0, minWidth: 0),
                              border: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (pickedLat != null && pickedLng != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        '✓ Đã gắn kèm tọa độ GPS cho Google Maps',
                        style: GoogleFonts.beVietnamPro(fontSize: 11, fontWeight: FontWeight.w600, color: const Color(0xFF16A34A)),
                      ),
                    ],
                    const SizedBox(height: 14),

                    // 2. Ô Số điện thoại
                    Text(
                      'Số điện thoại liên lạc *',
                      style: GoogleFonts.beVietnamPro(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.black87),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.grey.shade200, width: 1.2),
                      ),
                      child: TextField(
                        controller: phoneController,
                        keyboardType: TextInputType.phone,
                        style: GoogleFonts.beVietnamPro(fontSize: 14),
                        decoration: InputDecoration(
                          hintText: 'Nhập số điện thoại để người nhận liên hệ...',
                          hintStyle: GoogleFonts.beVietnamPro(fontSize: 13.5, color: Colors.grey.shade400),
                          prefixIcon: const Icon(Icons.phone_outlined, color: Color(0xFF0F766E), size: 20),
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // 3. Ô Ghi chú
                    Text(
                      'Ghi chú thêm (tùy chọn)',
                      style: GoogleFonts.beVietnamPro(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.black87),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.grey.shade200, width: 1.2),
                      ),
                      child: TextField(
                        controller: noteController,
                        style: GoogleFonts.beVietnamPro(fontSize: 14),
                        decoration: InputDecoration(
                          hintText: 'Ví dụ: Tầm 8h tối mình có nhà nhé...',
                          hintStyle: GoogleFonts.beVietnamPro(fontSize: 13.5, color: Colors.grey.shade400),
                          prefixIcon: const Icon(Icons.notes_rounded, color: Colors.grey, size: 20),
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Nút xác nhận / lưu
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        onPressed: () async {
                          final street = streetController.text.trim();
                          final area = areaController.text.trim();
                          if (street.isEmpty && area.isEmpty) {
                            AppToast.showWarning(context, 'Vui lòng nhập điểm hẹn');
                            return;
                          }
                          String fullAddress = street;
                          if (area.isNotEmpty) {
                            if (fullAddress.isEmpty) {
                              fullAddress = area;
                            } else if (!fullAddress.toLowerCase().contains(area.toLowerCase())) {
                              fullAddress = '$fullAddress, $area';
                            }
                          }
                          Navigator.pop(ctx);
                          AppToast.showInfo(
                            context,
                            isEditing ? 'Đang cập nhật thông tin hẹn...' : 'Đang gửi thông tin hẹn...',
                            isLoading: true,
                          );
                          final res = await _transactionService.confirmTransaction(
                            transactionId: transId,
                            pickupAddress: fullAddress,
                            phoneNumber: phoneController.text.trim(),
                            pickupNote: noteController.text.trim(),
                            pickupLat: pickedLat,
                            pickupLng: pickedLng,
                          );
                          if (res.success && mounted) {
                            AppToast.showSuccess(
                              context,
                              isEditing
                                  ? 'Đã cập nhật thông tin hẹn thành công!'
                                  : 'Đã xác nhận & gửi Thẻ Hẹn vào cuộc trò chuyện!',
                            );
                            _loadTransaction();
                            _loadMessages();
                          } else if (mounted) {
                            AppToast.showError(context, res.message);
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0F766E),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: Text(
                          isEditing ? 'Lưu thay đổi' : 'Xác nhận & Gửi thông tin hẹn',
                          style: GoogleFonts.beVietnamPro(fontSize: 14.5, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildAppointmentCardBubble(ChatMessage message) {
    Map<String, dynamic> cardData = {};
    try {
      final jsonStr = message.text!.replaceFirst('[APPOINTMENT_CARD]:', '');
      cardData = jsonDecode(jsonStr);
    } catch (_) {}

    final itemTitle = cardData['item_title'] ?? 'Món đồ chia sẻ';
    final address = cardData['pickup_address'] ?? 'Chưa có địa chỉ';
    final phone = cardData['phone_number'] ?? '';
    final note = cardData['pickup_note'] ?? '';
    final pickupLat = (cardData['pickup_lat'] as num?)?.toDouble();
    final pickupLng = (cardData['pickup_lng'] as num?)?.toDouble();
    final transId = int.tryParse(cardData['transaction_id']?.toString() ?? '') ?? 0;
    final isGiver = message.isMe || (widget.currentUserId == _activeTransaction?['giver_id']);
    final isCompleted = (_activeTransaction != null &&
            _activeTransaction?['id'] == transId &&
            _activeTransaction?['status'] == 'completed') ||
        cardData['status'] == 'completed';

    return Container(
      width: 290,
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: isCompleted ? Colors.grey.shade100 : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: isCompleted ? Colors.grey.shade300 : const Color(0xFF86EFAC), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: (isCompleted ? Colors.grey : const Color(0xFF16A34A)).withValues(alpha: 0.12),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Thẻ Hẹn
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isCompleted
                    ? [Colors.grey.shade500, Colors.grey.shade600]
                    : const [Color(0xFF0F766E), Color(0xFF16A34A)],
              ),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            ),
            child: Row(
              children: [
                const Icon(Icons.card_giftcard_rounded, color: Colors.white, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'THÔNG TIN HẸN LẤY ĐỒ',
                    style: GoogleFonts.beVietnamPro(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    isCompleted ? 'Đã nhận' : 'Đang hẹn',
                    style: GoogleFonts.beVietnamPro(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '📦 Món đồ: $itemTitle',
                  style: GoogleFonts.beVietnamPro(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.black87),
                ),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(Icons.place_rounded, size: 16, color: Color(0xFF0F766E)),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Địa chỉ cụ thể:',
                            style: GoogleFonts.beVietnamPro(
                              fontSize: 11,
                              color: Colors.grey.shade600,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            address,
                            style: GoogleFonts.beVietnamPro(
                              fontSize: 13,
                              color: Colors.black87,
                              fontWeight: FontWeight.w600,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (phone.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(Icons.phone_rounded, size: 16, color: Color(0xFF0F766E)),
                      const SizedBox(width: 6),
                      Text(
                        phone,
                        style: GoogleFonts.beVietnamPro(fontSize: 13, color: Colors.black87, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ],
                if (note.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.notes_rounded, size: 16, color: Colors.grey),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          note,
                          style: GoogleFonts.beVietnamPro(fontSize: 12, color: Colors.grey.shade700, fontStyle: FontStyle.italic),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                const Divider(height: 1),
                const SizedBox(height: 10),

                // Nút bấm hành động
                if (isGiver) ...[
                  // Nút Chỉnh sửa thông tin hẹn dành riêng cho Người đăng (Người cho)
                  SizedBox(
                    width: double.infinity,
                    height: 38,
                    child: OutlinedButton.icon(
                      onPressed: isCompleted
                          ? null
                          : () {
                              if (transId > 0) {
                                _showConfirmGiftBottomSheet(
                                  transId,
                                  itemTitle,
                                  isEditing: true,
                                  currentAddress: address != 'Chưa có địa chỉ' ? address : null,
                                  currentPhone: phone,
                                  currentNote: note,
                                  currentLat: pickupLat,
                                  currentLng: pickupLng,
                                );
                              }
                            },
                      icon: Icon(
                        isCompleted ? Icons.check_circle_outline_rounded : Icons.edit_note_rounded,
                        size: 18,
                        color: isCompleted ? Colors.grey : const Color(0xFF0F766E),
                      ),
                      label: Text(
                        isCompleted ? 'Đã hoàn thành hẹn lấy đồ' : 'Chỉnh sửa thông tin hẹn',
                        style: GoogleFonts.beVietnamPro(
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                          color: isCompleted ? Colors.grey : const Color(0xFF0F766E),
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: isCompleted ? Colors.grey : const Color(0xFF0F766E),
                        side: BorderSide(
                          color: isCompleted ? Colors.grey.shade300 : const Color(0xFF0F766E),
                          width: 1.2,
                        ),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                ] else ...[
                  // Nút Chỉ đường và Gọi ngay dành riêng cho Người nhận
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final opened = await LocationService.openGoogleMaps(
                              address: address,
                              lat: pickupLat,
                              lng: pickupLng,
                            );
                            if (!opened && mounted) {
                              AppToast.showInfo(context, 'Không thể mở Google Maps');
                            }
                          },
                          icon: const Icon(Icons.directions_rounded, size: 15),
                          label: Text('Chỉ đường', style: GoogleFonts.beVietnamPro(fontSize: 11.5, fontWeight: FontWeight.bold)),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF0F766E),
                            side: const BorderSide(color: Color(0xFF0F766E)),
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                      ),
                      if (phone.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () async {
                              try {
                                final ok = await PhoneDialer.openDialer(phone);
                                if (!ok && mounted) {
                                  AppToast.showInfo(context, 'Không thể thực hiện cuộc gọi');
                                }
                              } catch (_) {
                                if (mounted) {
                                  AppToast.showInfo(context, 'Không thể thực hiện cuộc gọi');
                                }
                              }
                            },
                            icon: const Icon(Icons.call_rounded, size: 15),
                            label: Text('Gọi ngay', style: GoogleFonts.beVietnamPro(fontSize: 11.5, fontWeight: FontWeight.bold)),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0F766E),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: TextButton.icon(
                    onPressed: () async {
                      if (transId > 0) {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => TransactionStatusScreen(
                              transactionId: transId,
                              currentUserId: widget.currentUserId,
                            ),
                          ),
                        );
                        _loadTransaction();
                      }
                    },
                    icon: const Icon(Icons.timeline_rounded, size: 16, color: Color(0xFF0F766E)),
                    label: Text(
                      isGiver
                          ? 'Xem tiến trình giao dịch ›'
                          : 'Xem tiến trình & Chụp ảnh xác nhận ›',
                      style: GoogleFonts.beVietnamPro(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF0F766E),
                      ),
                    ),
                  ),
                ),
                if (isGiver && _activeTransaction != null && (_activeTransaction?['status'] == 'confirmed' || _activeTransaction?['status'] == 'delivering')) ...[
                  const SizedBox(height: 4),
                  Center(
                    child: TextButton(
                      onPressed: () {
                        if (transId > 0) {
                          _confirmCancelGift(transId, itemTitle);
                        }
                      },
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text('Hủy chốt & Mở lại bài đăng', style: GoogleFonts.beVietnamPro(fontSize: 11, color: Colors.redAccent, fontWeight: FontWeight.w600)),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTransactionCancelledBubble(ChatMessage message) {
    Map<String, dynamic> cardData = {};
    try {
      final jsonStr = message.text!.replaceFirst('[TRANSACTION_CANCELLED]:', '');
      cardData = jsonDecode(jsonStr);
    } catch (_) {}

    final itemTitle = cardData['item_title'] ?? 'Món đồ';
    final reason = cardData['reason'] ?? 'Giao dịch đã bị hủy và món đồ được mở lại trên Bảng tin.';

    return Container(
      width: 290,
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFECACA), width: 1.2),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: const BoxDecoration(
              color: Color(0xFFFEE2E2),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.info_outline_rounded, color: Color(0xFFDC2626), size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Đã hủy chốt: $itemTitle',
                  style: GoogleFonts.beVietnamPro(fontSize: 13, fontWeight: FontWeight.bold, color: const Color(0xFF991B1B)),
                ),
                const SizedBox(height: 4),
                Text(
                  reason,
                  style: GoogleFonts.beVietnamPro(fontSize: 11.5, color: const Color(0xFFB91C1C), height: 1.3),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLocationCardBubble(ChatMessage message) {
    Map<String, dynamic> cardData = {};
    try {
      final jsonStr = message.text!.replaceFirst('[LOCATION_CARD]:', '');
      cardData = jsonDecode(jsonStr);
    } catch (_) {}

    final address = cardData['address'] ?? 'Vị trí đã chia sẻ';
    final lat = (cardData['lat'] as num?)?.toDouble();
    final lng = (cardData['lng'] as num?)?.toDouble();
    final isMe = message.isMe;

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        width: 270,
        margin: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFF99F6E4), width: 1.2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Map header mockup banner
            Container(
              height: 56,
              width: double.infinity,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF0F766E), Color(0xFF0D9488)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.vertical(top: Radius.circular(15)),
              ),
              child: Center(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.location_on_rounded, color: Colors.white, size: 22),
                    const SizedBox(width: 6),
                    Text(
                      'ĐIỂM HẸN / VỊ TRÍ',
                      style: GoogleFonts.beVietnamPro(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 12.5,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.place_outlined, color: Color(0xFF0F766E), size: 18),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          address,
                          style: GoogleFonts.beVietnamPro(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Colors.grey.shade900,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    height: 38,
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        final opened = await LocationService.openGoogleMaps(
                          address: address,
                          lat: lat,
                          lng: lng,
                        );
                        if (!opened && mounted) {
                          AppToast.showInfo(context, 'Không thể mở Google Maps');
                        }
                      },
                      icon: const Icon(Icons.directions_rounded, size: 16),
                      label: Text('Mở Google Maps chỉ đường', style: GoogleFonts.beVietnamPro(fontSize: 12, fontWeight: FontWeight.bold)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0F766E),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      _formatTime(message.createdAt),
                      style: GoogleFonts.manrope(color: Colors.black45, fontSize: 10),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showShareLocationDialog() async {
    String defaultAddress = '';
    try {
      final token = await AuthSessionService().getToken();
      if (token != null) {
        final meRes = await AuthApiService().getMe(token: token);
        if (meRes.success && meRes.data != null) {
          defaultAddress = (meRes.data?['address'] ?? meRes.data?['current_address'] ?? '').toString();
        }
      }
    } catch (_) {}

    if (!mounted) return;
    final locationController = TextEditingController(text: defaultAddress);
    double? pickedLat;
    double? pickedLng;
    bool isDetectingGps = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 18,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(2)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(color: const Color(0xFFE6F4EA), borderRadius: BorderRadius.circular(10)),
                        child: const Icon(Icons.share_location_rounded, color: Color(0xFF0F766E), size: 22),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Chia sẻ vị trí & Điểm hẹn', style: GoogleFonts.beVietnamPro(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black87)),
                            Text('Gửi địa chỉ cụ thể kèm chỉ đường Google Maps', style: GoogleFonts.beVietnamPro(fontSize: 12, color: Colors.grey.shade600)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Địa chỉ cụ thể / Điểm hẹn',
                          style: GoogleFonts.beVietnamPro(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.grey.shade800),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: isDetectingGps
                            ? null
                            : () async {
                                setSheetState(() => isDetectingGps = true);
                                final detected = await LocationService.detectDetailedAddress();
                                if (!ctx.mounted) return;
                                setSheetState(() {
                                  isDetectingGps = false;
                                  if (detected != null) {
                                    pickedLat = (detected['lat'] as num?)?.toDouble();
                                    pickedLng = (detected['lng'] as num?)?.toDouble();
                                    final full = (detected['fullAddress'] ?? '').toString().trim();
                                    if (full.isNotEmpty) {
                                      locationController.text = full;
                                    }
                                  }
                                });
                                if (detected != null && mounted) {
                                  AppToast.showSuccess(context, 'Đã lấy vị trí GPS hiện tại!');
                                } else if (mounted) {
                                  AppToast.showWarning(context, 'Không lấy được GPS, hãy nhập địa chỉ cụ thể.');
                                }
                              },
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        icon: isDetectingGps
                            ? const SizedBox(
                                width: 13,
                                height: 13,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF0F766E)),
                              )
                            : const Icon(Icons.my_location_rounded, size: 15, color: Color(0xFF0F766E)),
                        label: Text(
                          isDetectingGps ? 'Đang định vị...' : 'Lấy GPS',
                          style: GoogleFonts.beVietnamPro(fontSize: 12, fontWeight: FontWeight.w700, color: const Color(0xFF0F766E)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: locationController,
                    style: GoogleFonts.beVietnamPro(fontSize: 14),
                    onChanged: (_) {
                      if (pickedLat != null || pickedLng != null) {
                        pickedLat = null;
                        pickedLng = null;
                      }
                    },
                    decoration: InputDecoration(
                      hintText: 'Nhập số nhà, tên đường, quán cafe hoặc điểm mốc...',
                      prefixIcon: const Icon(Icons.place_rounded, color: Color(0xFF0F766E), size: 20),
                      filled: true,
                      fillColor: const Color(0xFFF9FAFB),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                  ),
                  if (pickedLat != null && pickedLng != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      '✓ Đã gắn tọa độ GPS chính xác cho Google Maps',
                      style: GoogleFonts.beVietnamPro(fontSize: 11, fontWeight: FontWeight.w600, color: const Color(0xFF16A34A)),
                    ),
                  ],
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        final addr = locationController.text.trim();
                        if (addr.isEmpty) {
                          AppToast.showWarning(context, 'Vui lòng nhập địa chỉ muốn chia sẻ');
                          return;
                        }
                        Navigator.pop(ctx);
                        final cardPayload = jsonEncode({
                          'address': addr,
                          'sender_name': 'Bạn',
                          if (pickedLat != null) 'lat': pickedLat,
                          if (pickedLng != null) 'lng': pickedLng,
                        });
                        _sendMessage(customText: '[LOCATION_CARD]:$cardPayload');
                      },
                      icon: const Icon(Icons.near_me_rounded, size: 18),
                      label: Text('Gửi vị trí & Bản đồ', style: GoogleFonts.beVietnamPro(fontSize: 14, fontWeight: FontWeight.bold)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0F766E),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _confirmDeleteConversation() async {
    final convId = _conversationId;
    if (convId == null || convId <= 0) {
      setState(() => _messages.clear());
      if (mounted) Navigator.pop(context, true);
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: const BoxDecoration(
                color: Color(0xFFFEE2E2),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.delete_outline_rounded, color: Color(0xFFDC2626), size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Xóa cuộc trò chuyện?',
                style: GoogleFonts.beVietnamPro(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          'Toàn bộ lịch sử tin nhắn với ${widget.recipientName} sẽ bị xóa khỏi danh sách của bạn (không ảnh hưởng đến phía đối phương).',
          style: GoogleFonts.beVietnamPro(fontSize: 13.5, color: Colors.grey.shade700, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'Hủy',
              style: GoogleFonts.beVietnamPro(color: Colors.grey.shade600, fontWeight: FontWeight.w600),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: Text('Xóa tin nhắn', style: GoogleFonts.beVietnamPro(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    AppToast.showInfo(context, 'Đang xóa cuộc trò chuyện...', isLoading: true);
    final res = await _apiService.deleteConversation(conversationId: convId);
    if (!mounted) return;

    if (res.success) {
      AppToast.showSuccess(context, 'Đã xóa cuộc trò chuyện');
      Navigator.pop(context, true);
    } else {
      AppToast.showError(context, res.message);
    }
  }

  Future<void> _showReportUserBottomSheet() async {
    final reasons = [
      'Lừa đảo / Yêu cầu chuyển tiền',
      'Ngôn từ không phù hợp / Xúc phạm',
      'Không đến hẹn / Hủy kèo nhiều lần',
      'Spam / Quấy rối',
      'Lý do khác',
    ];
    String selectedReason = reasons.first;
    final detailController = TextEditingController();
    Uint8List? evidenceBytes;
    String? evidenceFileName;
    bool isSubmitting = false;

    Future<void> pickEvidence(
      ImageSource source,
      void Function(void Function()) setSheetState,
    ) async {
      try {
        final picker = ImagePicker();
        final picked = await picker.pickImage(
          source: source,
          maxWidth: 1280,
          maxHeight: 1280,
          imageQuality: 85,
        );
        if (picked == null) return;
        final bytes = await picked.readAsBytes();
        setSheetState(() {
          evidenceBytes = bytes;
          evidenceFileName = picked.name;
        });
      } catch (_) {
        if (mounted) {
          AppToast.showWarning(context, 'Không thể chọn ảnh minh chứng');
        }
      }
    }

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 16,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.grey.shade300,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF3C7),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.flag_rounded, color: Color(0xFFD97706), size: 22),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Báo cáo ${widget.recipientName}',
                                style: GoogleFonts.beVietnamPro(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.black87,
                                ),
                              ),
                              Text(
                                'Chọn lý do để quản trị viên kiểm tra và xử lý',
                                style: GoogleFonts.beVietnamPro(
                                  fontSize: 12,
                                  color: Colors.grey.shade600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    ...reasons.map((reason) {
                      final isSelected = selectedReason == reason;
                      return InkWell(
                        onTap: () => setSheetState(() => selectedReason = reason),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: isSelected ? const Color(0xFFECFDF5) : const Color(0xFFF9FAFB),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isSelected ? const Color(0xFF0F766E) : Colors.grey.shade200,
                              width: isSelected ? 1.3 : 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                isSelected ? Icons.radio_button_checked : Icons.radio_button_off,
                                size: 20,
                                color: isSelected ? const Color(0xFF0F766E) : Colors.grey.shade400,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  reason,
                                  style: GoogleFonts.beVietnamPro(
                                    fontSize: 13.5,
                                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                                    color: Colors.black87,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 6),
                    TextField(
                      controller: detailController,
                      maxLines: 2,
                      style: GoogleFonts.beVietnamPro(fontSize: 13.5),
                      decoration: InputDecoration(
                        hintText: 'Mô tả thêm chi tiết (không bắt buộc)...',
                        hintStyle: GoogleFonts.beVietnamPro(fontSize: 13, color: Colors.grey.shade500),
                        filled: true,
                        fillColor: const Color(0xFFF9FAFB),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Ảnh minh chứng (không bắt buộc)',
                      style: GoogleFonts.beVietnamPro(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey.shade700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (evidenceBytes == null)
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: isSubmitting
                                  ? null
                                  : () => pickEvidence(ImageSource.gallery, setSheetState),
                              icon: const Icon(Icons.photo_library_outlined, size: 18),
                              label: Text(
                                'Chọn từ thư viện',
                                style: GoogleFonts.beVietnamPro(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFF0F766E),
                                side: BorderSide(color: Colors.grey.shade300),
                                backgroundColor: const Color(0xFFF9FAFB),
                                padding: const EdgeInsets.symmetric(vertical: 11),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: isSubmitting
                                  ? null
                                  : () => pickEvidence(ImageSource.camera, setSheetState),
                              icon: const Icon(Icons.camera_alt_outlined, size: 18),
                              label: Text(
                                'Chụp ảnh',
                                style: GoogleFonts.beVietnamPro(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFF0F766E),
                                side: BorderSide(color: Colors.grey.shade300),
                                backgroundColor: const Color(0xFFF9FAFB),
                                padding: const EdgeInsets.symmetric(vertical: 11),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                            ),
                          ),
                        ],
                      )
                    else
                      Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.memory(
                              evidenceBytes!,
                              width: double.infinity,
                              height: 150,
                              fit: BoxFit.cover,
                            ),
                          ),
                          Positioned(
                            top: 8,
                            right: 8,
                            child: GestureDetector(
                              onTap: isSubmitting
                                  ? null
                                  : () => setSheetState(() {
                                        evidenceBytes = null;
                                        evidenceFileName = null;
                                      }),
                              child: Container(
                                padding: const EdgeInsets.all(5),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.65),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.close_rounded, color: Colors.white, size: 16),
                              ),
                            ),
                          ),
                        ],
                      ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: ElevatedButton.icon(
                        onPressed: isSubmitting
                            ? null
                            : () async {
                                setSheetState(() => isSubmitting = true);
                                final activeItemId =
                                    int.tryParse(_activeTransaction?['item_id']?.toString() ?? '');
                                final res = await _apiService.reportConversation(
                                  conversationId: _conversationId ?? 0,
                                  partnerId: widget.recipientId,
                                  reason: selectedReason,
                                  detail: detailController.text.trim(),
                                  itemId: activeItemId,
                                  evidenceBytes: evidenceBytes,
                                  evidenceFileName: evidenceFileName,
                                );
                                if (!ctx.mounted) return;
                                Navigator.pop(ctx);
                                if (!mounted) return;
                                if (res.success) {
                                  AppToast.showSuccess(context, res.message);
                                } else {
                                  AppToast.showError(context, res.message);
                                }
                              },
                        icon: isSubmitting
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.send_rounded, size: 18),
                        label: Text(
                          isSubmitting ? 'Đang gửi báo cáo...' : 'Gửi báo cáo',
                          style: GoogleFonts.beVietnamPro(fontSize: 14, fontWeight: FontWeight.bold),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFDC2626),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
