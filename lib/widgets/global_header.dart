import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../utils/subscription_manager.dart';

class GlobalHeader extends StatefulWidget implements PreferredSizeWidget {
  final int selectedIndex;

  const GlobalHeader({
    super.key,
    required this.selectedIndex,
  });

  @override
  State<GlobalHeader> createState() => _GlobalHeaderState();

  @override
  Size get preferredSize => Size.fromHeight(selectedIndex == 0 ? 125 : 70);
}

class _GlobalHeaderState extends State<GlobalHeader> {
  String _username = '';

  @override
  void initState() {
    super.initState();
    _loadUsername();
  }

  Future<void> _loadUsername() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final storedName = prefs.getString('user_username');
      if (storedName != null && storedName.trim().isNotEmpty) {
        if (mounted) {
          setState(() {
            _username = storedName.trim();
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _username = 'User';
          });
        }
      }
    } catch (e) {
      debugPrint('Error loading username in header: $e');
      if (mounted) {
        setState(() {
          _username = 'User';
        });
      }
    }
  }

  String _getTitle() {
    switch (widget.selectedIndex) {
      case 1:
        return 'Quotations';
      case 2:
        return 'Customers';
      case 3:
        return 'Profile';
      default:
        return '';
    }
  }

  String _getGreeting() {
    final hour = DateTime.now().hour;
    if (hour >= 5 && hour < 12) {
      return 'Good Morning,';
    } else if (hour >= 12 && hour < 17) {
      return 'Good Afternoon,';
    } else {
      return 'Good Evening,';
    }
  }

  Widget _buildNoteButton(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.edit_note_rounded, color: Colors.blueGrey, size: 28),
      onPressed: () async {
        final isSub = await SubscriptionManager.isSubscribedLocal();
        if (!isSub) {
          if (context.mounted) {
            Navigator.of(context).pushNamed('/subscription');
          }
        } else {
          if (context.mounted) {
            Navigator.of(context).pushNamed('/notes');
          }
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.only(left: 28, right: 12, top: 12, bottom: 12),
          child: widget.selectedIndex == 0
              ? Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _getGreeting(),
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              color: Colors.blueGrey.shade500,
                            ),
                          ),
                          Text(
                            _username.isNotEmpty ? _username : 'Loading...',
                            style: TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                              color: Colors.blueGrey.shade900,
                              letterSpacing: -0.5,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Welcome back! Here is your business overview.',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: Colors.blueGrey.shade400,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    _buildNoteButton(context),
                  ],
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _getTitle(),
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        color: Colors.black,
                      ),
                    ),
                    _buildNoteButton(context),
                  ],
                ),
        ),
      ),
    );
  }
}
