import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../constants/app_colors.dart';
import '../constants/app_spacing.dart';
import '../l10n/app_localizations.dart';
import '../services/auth_service.dart';
import '../utils/feedback.dart';
import '../widgets/dashboard_components.dart';

class RoleSelectionScreen extends StatefulWidget {
  const RoleSelectionScreen({super.key});

  @override
  State<RoleSelectionScreen> createState() => _RoleSelectionScreenState();
}

class _RoleSelectionScreenState extends State<RoleSelectionScreen>
    with TickerProviderStateMixin {
  final _authService = AuthService();

  bool _isLoading = false;
  String? _selectedRole;
  late AnimationController _fadeController;
  late AnimationController _slideController;
  late Animation<double> _fadeAnim;
  late Animation<Offset> _slideAnim;

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _slideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
    );
    _fadeAnim = CurvedAnimation(parent: _fadeController, curve: Curves.easeOut);
    _slideAnim = Tween<Offset>(
      begin: const Offset(0, 0.06),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(parent: _slideController, curve: Curves.easeOutCubic),
    );

    Future.delayed(const Duration(milliseconds: 60), () {
      if (!mounted) return;
      _fadeController.forward();
      _slideController.forward();
    });
  }

  @override
  void dispose() {
    _fadeController.dispose();
    _slideController.dispose();
    super.dispose();
  }

  Future<void> _handleRoleSelection(String role) async {
    if (_isLoading) return;
    setState(() {
      _isLoading = true;
      _selectedRole = role;
    });

    try {
      User? user = _authService.currentUser;
      if (user == null) throw StateError('Please sign in first.');
      {
        await _authService.switchMode(role);
      }
      if (!mounted) return;
      Navigator.pushReplacementNamed(
        context,
        role == 'donor' ? '/donor' : '/receiver',
      );
      setState(() => _isLoading = false);
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        AppFeedback.error(context, e);
      }
    }
  }

  Future<void> _backToLogin() async {
    await _authService.signOut();
    if (!mounted) return;
    Navigator.of(context).pushReplacementNamed('/login');
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.sizeOf(context).height;
    final c = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final donorAccent = c.primary;
    final receiverAccent = c.secondary;

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: c.surface,
        body: Stack(
          children: [
            Positioned(
              top: -80,
              right: -60,
              child: Container(
                width: 280,
                height: 280,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      donorAccent.withValues(alpha: isDark ? 0.20 : 0.08),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 40,
              left: -80,
              child: Container(
                width: 240,
                height: 240,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      receiverAccent.withValues(alpha: isDark ? 0.16 : 0.07),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            CustomPaint(
              size: Size(
                MediaQuery.sizeOf(context).width,
                MediaQuery.sizeOf(context).height,
              ),
              painter: _GridPainter(
                color: c.outlineVariant.withValues(alpha: isDark ? 0.18 : 0.28),
              ),
            ),
            SafeArea(
              child: FadeTransition(
                opacity: _fadeAnim,
                child: SlideTransition(
                  position: _slideAnim,
                  child: SingleChildScrollView(
                    physics: const ClampingScrollPhysics(),
                    padding: EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: (screenHeight * 0.04).clamp(16.0, 40.0),
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 960),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(11),
                                    gradient: AppColors.primaryGradient,
                                  ),
                                  child: const Icon(
                                    Icons.water_drop_rounded,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  'Blood Connect',
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(fontWeight: FontWeight.w800),
                                ),
                              ],
                            ),

                            const SizedBox(height: 22),

                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: donorAccent.withValues(alpha: 0.35),
                                ),
                                borderRadius: BorderRadius.circular(
                                  AppSpacing.radiusFull,
                                ),
                                color: c.primaryContainer.withValues(
                                  alpha: 0.55,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: donorAccent,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    dashboardText(
                                      context,
                                      'SELECT MODE',
                                      'موڈ منتخب کریں',
                                    ),
                                    style: TextStyle(
                                      color: c.onPrimaryContainer,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 1.0,
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            const SizedBox(height: 20),

                            Text(
                              AppLocalizations.of(context).howCanHelp,
                              style: Theme.of(context).textTheme.displaySmall
                                  ?.copyWith(color: c.onSurface),
                            ),

                            const SizedBox(height: 8),

                            Text(
                              AppLocalizations.of(context).chooseContinue,
                              style: Theme.of(context).textTheme.bodyLarge
                                  ?.copyWith(color: c.onSurfaceVariant),
                            ),

                            const SizedBox(height: 28),

                            LayoutBuilder(
                              builder: (context, constraints) {
                                final twoColumns = constraints.maxWidth >= 760;
                                final cardWidth =
                                    twoColumns
                                        ? (constraints.maxWidth - 16) / 2
                                        : constraints.maxWidth;
                                return Wrap(
                                  spacing: 16,
                                  runSpacing: 16,
                                  children: [
                                    SizedBox(
                                      width: cardWidth,
                                      child: _RoleCard(
                                        icon: Icons.volunteer_activism_rounded,
                                        badge: dashboardText(
                                          context,
                                          'SAVE A LIFE',
                                          'زندگی بچائیں',
                                        ),
                                        title: dashboardText(
                                          context,
                                          'Donate Blood',
                                          'خون عطیہ کریں',
                                        ),
                                        description: dashboardText(
                                          context,
                                          'Share availability and respond to nearby requests.',
                                          'اپنی دستیابی بتائیں اور قریبی درخواستوں پر مدد کریں۔',
                                        ),
                                        ctaLabel: dashboardText(
                                          context,
                                          'Continue as Donor',
                                          'بطور عطیہ دہندہ جاری رکھیں',
                                        ),
                                        accentColor: donorAccent,
                                        isLoading:
                                            _isLoading &&
                                            _selectedRole == 'donor',
                                        isSelected: _selectedRole == 'donor',
                                        onTap:
                                            () => _handleRoleSelection('donor'),
                                      ),
                                    ),
                                    SizedBox(
                                      width: cardWidth,
                                      child: _RoleCard(
                                        icon: Icons.local_hospital_rounded,
                                        badge: dashboardText(
                                          context,
                                          'FIND A DONOR',
                                          'عطیہ دہندہ تلاش کریں',
                                        ),
                                        title: dashboardText(
                                          context,
                                          'Request Blood',
                                          'خون کی درخواست کریں',
                                        ),
                                        description: dashboardText(
                                          context,
                                          'Find compatible blood donors near your hospital.',
                                          'قریبی ہسپتال کے لیے موزوں عطیہ دہندگان تلاش کریں۔',
                                        ),
                                        ctaLabel: dashboardText(
                                          context,
                                          'Continue as Receiver',
                                          'بطور وصول کنندہ جاری رکھیں',
                                        ),
                                        accentColor: receiverAccent,
                                        isLoading:
                                            _isLoading &&
                                            _selectedRole == 'receiver',
                                        isSelected: _selectedRole == 'receiver',
                                        onTap:
                                            () => _handleRoleSelection(
                                              'receiver',
                                            ),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),

                            const SizedBox(height: 28),

                            Center(
                              child: OutlinedButton.icon(
                                onPressed: _isLoading ? null : _backToLogin,
                                icon: Icon(
                                  Icons.logout_rounded,
                                  size: 18,
                                  color: c.onSurfaceVariant,
                                ),
                                label: Text(
                                  AppLocalizations.of(context).backToLogin,
                                  style: TextStyle(color: c.onSurfaceVariant),
                                ),
                              ),
                            ),

                            const SizedBox(height: 12),
                          ],
                        ),
                      ),
                    ),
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

class _RoleCard extends StatefulWidget {
  final IconData icon;
  final String badge;
  final String title;
  final String description;
  final String ctaLabel;
  final Color accentColor;
  final bool isSelected;
  final bool isLoading;
  final VoidCallback onTap;

  const _RoleCard({
    required this.icon,
    required this.badge,
    required this.title,
    required this.description,
    required this.ctaLabel,
    required this.accentColor,
    required this.isSelected,
    required this.isLoading,
    required this.onTap,
  });

  @override
  State<_RoleCard> createState() => _RoleCardState();
}

class _RoleCardState extends State<_RoleCard> {
  bool _pressed = false;
  bool _hovering = false;

  Widget _iconBox() => Container(
    width: 56,
    height: 56,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(16),
      color: widget.accentColor.withValues(alpha: 0.12),
      border: Border.all(color: widget.accentColor.withValues(alpha: 0.28)),
    ),
    child: Icon(widget.icon, color: widget.accentColor, size: 28),
  );

  Widget _copy(ColorScheme c) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: widget.accentColor.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          widget.badge,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: widget.accentColor,
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.0,
          ),
        ),
      ),
      const SizedBox(height: 8),
      Text(
        widget.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(
          context,
        ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 4),
      Text(
        widget.description,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: c.onSurfaceVariant,
          height: 1.4,
        ),
      ),
    ],
  );

  Widget _cta({required bool compact}) => ConstrainedBox(
    constraints: BoxConstraints(
      minHeight: 48,
      minWidth: compact ? double.infinity : 176,
    ),
    child: Center(
      child:
          widget.isLoading
              ? SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: widget.accentColor,
                ),
              )
              : Container(
                width: compact ? double.infinity : null,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: widget.accentColor.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: widget.accentColor.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  mainAxisSize: compact ? MainAxisSize.max : MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        widget.ctaLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: widget.accentColor,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      Icons.arrow_forward_rounded,
                      color: widget.accentColor,
                      size: 16,
                    ),
                  ],
                ),
              ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final isLight = Theme.of(context).brightness == Brightness.light;
    final active = widget.isSelected || _pressed || _hovering;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) {
          setState(() => _pressed = false);
          widget.onTap();
        },
        onTapCancel: () => setState(() => _pressed = false),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          transform: Matrix4.translationValues(
            0,
            _hovering && !_pressed ? -3 : 0,
            0,
          ),
          constraints: const BoxConstraints(minHeight: 156),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
            color: c.surfaceContainerLow,
            border: Border.all(
              color:
                  active
                      ? widget.accentColor.withValues(alpha: 0.65)
                      : c.outlineVariant.withValues(alpha: 0.7),
              width: active ? 1.5 : 1,
            ),
            boxShadow:
                isLight || active
                    ? [
                      BoxShadow(
                        color:
                            active
                                ? widget.accentColor.withValues(alpha: 0.14)
                                : AppColors.shadowLight,
                        blurRadius: active ? 20 : 12,
                        offset: Offset(0, active ? 8 : 3),
                      ),
                    ]
                    : null,
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 520;
              if (compact) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _iconBox(),
                        const SizedBox(width: 16),
                        Expanded(child: _copy(c)),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _cta(compact: true),
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  _iconBox(),
                  const SizedBox(width: 16),
                  Expanded(child: _copy(c)),
                  const SizedBox(width: 16),
                  _cta(compact: false),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  final Color color;
  const _GridPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint =
        Paint()
          ..color = color
          ..strokeWidth = 0.7;

    const spacing = 42.0;

    for (double x = 0; x < size.width; x += spacing) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += spacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(_GridPainter oldDelegate) => oldDelegate.color != color;
}
