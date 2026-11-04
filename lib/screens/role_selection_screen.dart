import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../constants/app_colors.dart';
import '../constants/app_spacing.dart';
import '../services/auth_service.dart';
import '../l10n/app_localizations.dart';
import '../widgets/dashboard_components.dart';
import '../utils/feedback.dart';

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
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _slideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _fadeAnim = CurvedAnimation(parent: _fadeController, curve: Curves.easeOut);
    _slideAnim = Tween<Offset>(
      begin: const Offset(0, 0.12),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(parent: _slideController, curve: Curves.easeOutCubic),
    );

    Future.delayed(const Duration(milliseconds: 100), () {
      if (!mounted || _reduceMotion) return;
      _fadeController.forward();
      _slideController.forward();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion == _reduceMotion) return;
    _reduceMotion = reduceMotion;
    if (reduceMotion) {
      _fadeController.value = 1;
      _slideController.value = 1;
    }
  }

  @override
  void dispose() {
    _fadeController.dispose();
    _slideController.dispose();
    super.dispose();
  }

  Future<void> _handleRoleSelection(String role) async {
    if (_isLoading) return;
    await AppFeedback.confirmationHaptic();
    if (!mounted) return;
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              dashboardText(
                context,
                'Could not change account mode. Try again.',
                'اکاؤنٹ موڈ تبدیل نہیں ہو سکا۔ دوبارہ کوشش کریں۔',
              ),
            ),
            action: SnackBarAction(
              label: AppLocalizations.of(context).retry,
              onPressed: () => _handleRoleSelection(role),
            ),
          ),
        );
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
    final screenHeight = MediaQuery.of(context).size.height;

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: Stack(
          children: [
            // ── Background blobs ──
            Positioned(
              top: -80,
              right: -60,
              child: Container(
                width: 300,
                height: 300,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      AppColors.primaryRed.withValues(alpha: 0.35),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 60,
              left: -80,
              child: Container(
                width: 260,
                height: 260,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      AppColors.info.withValues(alpha: 0.25),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),

            // ── Grid lines ──
            CustomPaint(
              size: Size(
                MediaQuery.of(context).size.width,
                MediaQuery.of(context).size.height,
              ),
              painter: _GridPainter(),
            ),

            // ── Main content ──
            SafeArea(
              child: FadeTransition(
                opacity: _fadeAnim,
                child: SlideTransition(
                  position: _slideAnim,
                  child: SingleChildScrollView(
                    physics: const ClampingScrollPhysics(),
                    padding: EdgeInsets.symmetric(
                      horizontal: AppSpacing.xxl,
                      vertical: screenHeight * 0.05,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        // ✅ Cards capped at ~960px on desktop instead of
                        // stretching edge-to-edge with a lot of dead space;
                        // shrinks naturally to full width on mobile.
                        constraints: const BoxConstraints(maxWidth: 960),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // ✅ NEW — small brand mark (icon + wordmark)
                            // above the status badge, so this screen reads
                            // as part of the same product as Login/Signup
                            // instead of a disconnected "step 3" screen.
                            Row(
                              children: [
                                Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(
                                      AppSpacing.radiusSm,
                                    ),
                                    gradient: AppColors.primaryGradient,
                                  ),
                                  child: const Icon(
                                    Icons.water_drop_rounded,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Text(
                                  'BloodConnect',
                                  style: Theme.of(context).textTheme.titleMedium,
                                ),
                              ],
                            ),

                            SizedBox(height: screenHeight * 0.03),

                            // Badge
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: const Color(
                                    0xFFB71C1C,
                                  ).withValues(alpha: 0.6),
                                ),
                                borderRadius: BorderRadius.circular(30),
                                color: const Color(
                                  0xFFB71C1C,
                                ).withValues(alpha: 0.08),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 6,
                                    height: 6,
                                    decoration: const BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: AppColors.primaryLightRed,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  const Text(
                                    'Blood Connect',
                                    style: TextStyle(
                                      color: AppColors.primaryLightRed,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: 1.2,
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            SizedBox(height: screenHeight * 0.035),

                            // ✅ Action-first heading — covers both donor
                            // and receiver naturally, instead of "How will
                            // you help?" which read oddly for someone who
                            // just needs blood, not to give it.
                            Text(
                              AppLocalizations.of(context).howCanHelp,
                              style: Theme.of(context).textTheme.displaySmall,
                            ),

                            const SizedBox(height: 10),

                            Text(
                              AppLocalizations.of(context).chooseContinue,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.45),
                                fontSize: 15,
                                height: 1.5,
                              ),
                            ),

                            SizedBox(height: screenHeight * 0.045),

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
                                          'Register as a donor and help someone in need.',
                                          'عطیہ دہندہ کے طور پر رجسٹر ہوں اور ضرورت مند کی مدد کریں۔',
                                        ),
                                        ctaLabel: dashboardText(
                                          context,
                                          'Continue as Donor',
                                          'عطیہ دہندہ کے طور پر جاری رکھیں',
                                        ),
                                        accentColor: AppColors.primaryLightRed,
                                        glowColor: AppColors.primaryRed,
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
                                          'Find compatible blood donors near you.',
                                          'اپنے قریب موزوں خون عطیہ دہندگان تلاش کریں۔',
                                        ),
                                        ctaLabel: dashboardText(
                                          context,
                                          'Continue as Receiver',
                                          'درخواست گزار کے طور پر جاری رکھیں',
                                        ),
                                        accentColor: AppColors.info,
                                        glowColor: AppColors.info,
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

                            SizedBox(height: screenHeight * 0.04),

                            // ✅ Back-to-login moved to the bottom as a
                            // quiet closing line, outlined-button style,
                            // instead of competing with the heading at
                            // the top of the screen.
                            Center(
                              child: OutlinedButton.icon(
                                onPressed: _backToLogin,
                                icon: Icon(
                                  Icons.arrow_back_rounded,
                                  size: 16,
                                  color: Colors.white.withValues(alpha: 0.55),
                                ),
                                label: Text(
                                  dashboardText(
                                    context,
                                    'Already registered?  Back to Login',
                                    'پہلے سے رجسٹرڈ ہیں؟ لاگ ان پر واپس جائیں',
                                  ),
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                                style: OutlinedButton.styleFrom(
                                  side: BorderSide(
                                    color: Colors.white.withValues(alpha: 0.12),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 18,
                                    vertical: 12,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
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

// ─── Role Card ────────────────────────────────────────────────────────────
// ✅ Redesigned per spec: fixed compact height (~168px, no more sprawling
// empty space), left-aligned icon + copy, an explicit CTA pill with label
// text (not just a bare arrow circle) on the right, and a hover lift on
// desktop/web (translateY + border/shadow intensify) in addition to the
// existing tap-press feedback.
class _RoleCard extends StatefulWidget {
  final IconData icon;
  final String badge;
  final String title;
  final String description;
  final String ctaLabel;
  final Color accentColor;
  final Color glowColor;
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
    required this.glowColor,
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
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          widget.accentColor.withValues(alpha: 0.25),
          widget.glowColor.withValues(alpha: 0.1),
        ],
      ),
      border: Border.all(color: widget.accentColor.withValues(alpha: 0.2)),
    ),
    child: Icon(widget.icon, color: widget.accentColor, size: 26),
  );

  Widget _copy() => Column(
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
            fontSize: 10,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      const SizedBox(height: 8),
      Text(
        widget.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: 4),
      Text(
        widget.description,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ],
  );

  Widget _cta({required bool compact}) => SizedBox(
    width: compact ? double.infinity : 170,
    height: 42,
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
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: widget.accentColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: widget.accentColor.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        widget.ctaLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: widget.accentColor,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      Icons.arrow_forward_rounded,
                      color: widget.accentColor,
                      size: 15,
                    ),
                  ],
                ),
              ),
    ),
  );

  @override
  Widget build(BuildContext context) {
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
            _hovering && !_pressed ? -4 : 0,
            0,
          ),
          constraints: const BoxConstraints(minHeight: 160),
          child: Card(
            elevation: active ? 6 : 2,
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
              side: BorderSide(
                color: widget.accentColor.withValues(
                  alpha: active ? 0.55 : 0.18,
                ),
              ),
            ),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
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
                          const SizedBox(width: AppSpacing.md),
                          Expanded(child: _copy()),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      _cta(compact: true),
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    _iconBox(),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(child: _copy()),
                    const SizedBox(width: AppSpacing.md),
                    _cta(compact: false),
                  ],
                );
              },
            ),
          ),
        ),
      ),
      ),
    );
  }
}

// ─── Grid background painter ───────────────────────────────────────────
class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint =
        Paint()
          ..color = Colors.white.withValues(alpha: 0.03)
          ..strokeWidth = 0.8;

    const spacing = 40.0;

    for (double x = 0; x < size.width; x += spacing) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += spacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(_) => false;
}
