import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../services/auth_service.dart';
import '../services/push_navigation_service.dart';
import '../utils/account_policy.dart';
import '../constants/app_colors.dart';
import '../constants/app_spacing.dart'; // ✅ light-touch polish
import '../utils/app_animations.dart';
import '../l10n/app_localizations.dart';
import '../widgets/dashboard_components.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<double> _scaleAnimation;
  late Animation<double> _rotateAnimation;
  late Animation<double> _floatAnimation;
  late Animation<Color?> _colorAnimation;
  late Animation<double> _particleAnimation;

  final List<Particle> _particles = [];
  final Random _random = Random();
  bool _reduceMotion = false;
  bool _sessionError = false;
  bool _initializingSession = false;

  @override
  void initState() {
    super.initState();

    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarColor: AppColors.primaryDarkRed,
      ),
    );

    _initializeParticles();

    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2500),
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: const Interval(0.0, 0.6, curve: Curves.easeInOutCubic),
      ),
    );

    _scaleAnimation = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.0, end: 1.2),
        weight: 1.0,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.2, end: 1.0),
        weight: 1.0,
      ),
    ]).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOut),
    );

    _rotateAnimation = Tween<double>(begin: 0.0, end: 2 * pi).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: const Interval(0.0, 1.0, curve: Curves.linear),
      ),
    );

    _floatAnimation = Tween<double>(begin: 0.0, end: 20.0).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: const Interval(0.0, 1.0, curve: Curves.easeInOut),
      ),
    );

    _colorAnimation = ColorTween(
      begin: AppColors.primaryDarkRed,
      end: AppColors.primaryRed,
    ).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: const Interval(0.0, 1.0, curve: Curves.easeInOut),
      ),
    );

    _particleAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );

    _animationController.addStatusListener((status) {
      if (status == AnimationStatus.completed && !_reduceMotion) {
        _animationController.repeat(reverse: true);
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_reduceMotion) {
        _animationController.forward();
      }
    });

    Future.delayed(const Duration(seconds: 3), _initializeSession);
  }

  Future<void> _initializeSession() async {
    if (!mounted || _initializingSession) return;
    setState(() {
      _initializingSession = true;
      _sessionError = false;
    });

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      if (mounted) Navigator.pushReplacementNamed(context, '/login');
      return;
    }

    try {
      final data = await AuthService().initializeSession();
      if (!mounted) return;
      Navigator.pushReplacementNamed(context, AccountPolicy.route(data));
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => PushNavigationService.instance.sessionLanded(),
      );
    } catch (e) {
      if (mounted) setState(() => _sessionError = true);
    } finally {
      if (mounted) setState(() => _initializingSession = false);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion == _reduceMotion) return;
    _reduceMotion = reduceMotion;
    if (reduceMotion) {
      _animationController.stop();
      _animationController.value = 1;
    } else {
      _animationController.forward();
    }
  }

  void _initializeParticles() {
    for (int i = 0; i < 50; i++) {
      _particles.add(
        Particle(
          x: _random.nextDouble(),
          y: _random.nextDouble(),
          speed: 0.3 + _random.nextDouble() * 0.7,
          size: 2 + _random.nextDouble() * 6,
          opacity: 0.1 + _random.nextDouble() * 0.4,
        ),
      );
    }
  }

  void _updateParticles() {
    for (final particle in _particles) {
      particle.y -= 0.005 * particle.speed;
      if (particle.y < -0.1) {
        particle.y = 1.1;
        particle.x = _random.nextDouble();
      }
      particle.x += sin(particle.y * pi) * 0.003;
    }
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;

    return Scaffold(
      body: Stack(
        children: [
          FadeInAnimation(
            child: AnimatedBuilder(
        animation: Listenable.merge([
          _animationController,
          _fadeAnimation,
          _scaleAnimation,
          _rotateAnimation,
          _floatAnimation,
          _colorAnimation,
          _particleAnimation,
        ]),
        builder: (context, child) {
          _updateParticles();

          return Container(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment.topCenter,
                radius: 1.5,
                colors: [
                  _colorAnimation.value ?? AppColors.primaryDarkRed,
                  AppColors.primaryDarkRed,
                  AppColors.primaryRedDeep,
                ],
                stops: const [0.0, 0.7, 1.0],
              ),
            ),
            child: Stack(
              children: [
                for (final particle in _particles)
                  Positioned(
                    left: particle.x * screenSize.width,
                    top: particle.y * screenSize.height,
                    child: Opacity(
                      opacity: particle.opacity,
                      child: Transform.translate(
                        offset: Offset(
                          0,
                          sin(
                                (_particleAnimation.value + particle.x) *
                                    pi *
                                    2,
                              ) *
                              10,
                        ),
                        child: Container(
                          width: particle.size,
                          height: particle.size,
                          decoration: BoxDecoration(
                            color: AppColors.primaryLightRed,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.primaryLightRed.withValues(alpha: 0.5),
                                blurRadius: particle.size,
                                spreadRadius: particle.size / 2,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                Positioned(
                  top: -screenSize.height * 0.3,
                  right: -screenSize.width * 0.3,
                  child: Transform.rotate(
                    angle: _rotateAnimation.value,
                    child: Container(
                      width: screenSize.width * 0.8,
                      height: screenSize.width * 0.8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            AppColors.primaryLightRed.withValues(alpha: 0.3),
                            AppColors.primaryRed.withValues(alpha: 0.1),
                            Colors.transparent,
                          ],
                          stops: const [0.1, 0.5, 1.0],
                        ),
                      ),
                    ),
                  ),
                ),

                Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Transform.translate(
                        offset: Offset(0, -_floatAnimation.value),
                        child: Transform.scale(
                          scale: _scaleAnimation.value.clamp(0.0, 2.0),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Container(
                                width: 180,
                                height: 180,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: RadialGradient(
                                    colors: [
                                      Colors.white.withValues(alpha: 0.8),
                                      Colors.white.withValues(alpha: 0.1),
                                      Colors.transparent,
                                    ],
                                    stops: const [0.1, 0.5, 1.0],
                                  ),
                                ),
                              ),
                              Container(
                                width: 160,
                                height: 160,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [Colors.white, AppColors.primaryLightRed],
                                  ),
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppColors.primaryDarkRed.withValues(
                                        alpha: 0.6,
                                      ),
                                      blurRadius: 40,
                                      spreadRadius: 10,
                                      offset: const Offset(0, 20),
                                    ),
                                    BoxShadow(
                                      color: Colors.white.withValues(
                                        alpha: 0.3,
                                      ),
                                      blurRadius: 20,
                                      spreadRadius: -10,
                                      offset: const Offset(-10, -10),
                                    ),
                                  ],
                                ),
                                child: Center(
                                  child: ShaderMask(
                                    shaderCallback: (bounds) {
                                      return const LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [
                                          AppColors.primaryDarkRed,
                                          AppColors.primaryRed,
                                          AppColors.primaryLightRed,
                                        ],
                                        stops: [0.2, 0.5, 0.8],
                                      ).createShader(bounds);
                                    },
                                    child: const Icon(
                                      Icons.favorite,
                                      size: 100,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                              ...List.generate(8, (index) {
                                final angle = (index / 8) * 2 * pi;
                                final radius = 100;
                                final animValue =
                                    _animationController.value % 1.0;
                                final x =
                                    radius * cos(angle + animValue * pi / 2);
                                final y =
                                    radius * sin(angle + animValue * pi / 2);

                                return Positioned(
                                  left: 80 + x,
                                  top: 80 + y,
                                  child: Transform.scale(
                                    scale: (0.5 +
                                            0.5 *
                                                sin(
                                                  (animValue + index / 8) *
                                                      pi *
                                                      2,
                                                ))
                                        .clamp(0.0, 1.5),
                                    child: Container(
                                      width: 16,
                                      height: 24,
                                      decoration: const BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: [
                                            AppColors.primaryRed,
                                            AppColors.primaryDarkRed,
                                          ],
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                        ),
                                        borderRadius: BorderRadius.vertical(
                                          top: Radius.circular(8),
                                          bottom: Radius.circular(16),
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 50),

                      FadeTransition(
                        opacity: _fadeAnimation,
                        child: Column(
                          children: [
                            ShaderMask(
                              shaderCallback: (bounds) {
                                return LinearGradient(
                                  colors: [Colors.white, AppColors.primaryLightRed],
                                  stops: const [0.3, 1.0],
                                ).createShader(bounds);
                              },
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  dashboardText(context, 'BLOOD HERO', 'بلڈ ہیرو'),
                                  style: TextStyle(
                                    fontSize: 48,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 2.5,
                                    height: 1,
                                    shadows: [
                                      Shadow(
                                        color: AppColors.primaryDarkRed.withValues(
                                          alpha: 0.5,
                                        ),
                                        blurRadius: 20,
                                        offset: const Offset(0, 5),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            SizedBox(
                              height: 20,
                              child: Stack(
                                children: [
                                  Text(
                                    dashboardText(
                                      context,
                                      'LIFE SAVING NETWORK',
                                      'زندگی بچانے کا نیٹ ورک',
                                    ),
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: 5,
                                      color: Colors.white.withValues(
                                        alpha: 0.8,
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    bottom: 0,
                                    left: 0,
                                    child: AnimatedContainer(
                                      duration: const Duration(
                                        milliseconds: 500,
                                      ),
                                      width:
                                          200 *
                                          (_animationController.value *
                                              1.5 %
                                              1),
                                      height: 2,
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: [
                                            Colors.white,
                                            Colors.transparent,
                                          ],
                                        ),
                                        borderRadius: BorderRadius.circular(1),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 60),

                      SizedBox(
                        width: 200,
                        child: Column(
                          children: [
                            Stack(
                              children: [
                                Container(
                                  height: 4,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 100),
                                  height: 4,
                                  width:
                                      200 * (_animationController.value % 1.0),
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [Colors.white, AppColors.primaryLightRed],
                                    ),
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  dashboardText(
                                    context,
                                    'INITIALIZING SYSTEM',
                                    'سسٹم شروع ہو رہا ہے',
                                  ),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 2,
                                    color: Colors.white.withValues(alpha: 0.9),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                ...List.generate(3, (index) {
                                  final dotOpacity =
                                      (_animationController.value * 3 % 1) >
                                              index / 3
                                          ? 1.0
                                          : 0.3;
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 2,
                                    ),
                                    child: Opacity(
                                      opacity: dotOpacity,
                                      child: Container(
                                        width: 6,
                                        height: 6,
                                        decoration: const BoxDecoration(
                                          color: Colors.white,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                    ),
                                  );
                                }),
                              ],
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 40),

                      FadeTransition(
                        opacity: _fadeAnimation,
                        child: Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 30,
                          runSpacing: 12,
                          children: [
                            _buildStatCounter(
                              dashboardText(context, 'DONATE', 'عطیہ'),
                              dashboardText(context, 'Blood', 'خون'),
                            ),
                            _buildStatCounter(
                              dashboardText(context, 'CONNECT', 'رابطہ'),
                              dashboardText(context, 'Donors', 'عطیہ دہندگان'),
                            ),
                            _buildStatCounter(
                              dashboardText(context, 'REQUEST', 'درخواست'),
                              dashboardText(context, 'Help', 'مدد'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: Transform.translate(
                    offset: Offset(
                      0,
                      sin((_animationController.value % 1.0) * pi * 2) * 10,
                    ),
                    child: Container(
                      height: 80,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            Colors.white.withValues(alpha: 0.1),
                          ],
                        ),
                      ),
                      child: CustomPaint(
                        painter: _WavePainter(
                          animationValue: _animationController.value % 1.0,
                        ),
                        size: Size(screenSize.width, 80),
                      ),
                    ),
                  ),
                ),

                Positioned(
                  top: 60,
                  right: 30,
                  child: FadeTransition(
                    opacity: _fadeAnimation,
                    child: Transform.rotate(
                      angle: pi / 4,
                      child: Container(
                        width: 80,
                        height: 80,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [AppColors.primaryLightRed, AppColors.primaryDarkRed],
                          ),
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.primaryLightRed.withValues(alpha: 0.5),
                              blurRadius: 20,
                              spreadRadius: 5,
                            ),
                          ],
                        ),
                        child: Center(
                          child: Transform.rotate(
                            angle: -pi / 4,
                            child: const Icon(
                              Icons.verified,
                              color: Colors.white,
                              size: 32,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
          ),
          if (_sessionError)
            Positioned.fill(
              child: ColoredBox(
                color: Colors.black54,
                child: SafeArea(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpacing.xl),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.cloud_off_outlined,
                                  color: AppColors.primaryRed,
                                  size: 40,
                                ),
                                const SizedBox(height: AppSpacing.md),
                                Text(
                                  dashboardText(
                                    context,
                                    'Could not load your session',
                                    'سیشن لوڈ نہیں ہو سکا',
                                  ),
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                Text(
                                  dashboardText(
                                    context,
                                    'Check your connection and try again.',
                                    'اپنا انٹرنیٹ کنکشن چیک کر کے دوبارہ کوشش کریں۔',
                                  ),
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                                const SizedBox(height: AppSpacing.lg),
                                FilledButton.icon(
                                  onPressed:
                                      _initializingSession
                                          ? null
                                          : _initializeSession,
                                  icon:
                                      _initializingSession
                                          ? const SizedBox.square(
                                            dimension: 18,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          )
                                          : const Icon(Icons.refresh),
                                  label: Text(
                                    AppLocalizations.of(context).retry,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildStatCounter(String title, String value) {
    return Column(
      children: [
        ShaderMask(
          shaderCallback: (bounds) {
            return LinearGradient(
              colors: [Colors.white, AppColors.primaryLightRed],
            ).createShader(bounds);
          },
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w900,
              height: 1,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          title,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            letterSpacing: 1,
            color: Colors.white.withValues(alpha: 0.7),
          ),
        ),
      ],
    );
  }
}

class Particle {
  double x;
  double y;
  double speed;
  double size;
  double opacity;

  Particle({
    required this.x,
    required this.y,
    required this.speed,
    required this.size,
    required this.opacity,
  });
}

class _WavePainter extends CustomPainter {
  final double animationValue;

  _WavePainter({required this.animationValue});

  @override
  void paint(Canvas canvas, Size size) {
    final paint =
        Paint()
          ..color = Colors.white.withValues(alpha: 0.3)
          ..style = PaintingStyle.fill;

    final path = Path();
    path.moveTo(0, size.height * 0.5);

    for (double i = 0; i < size.width; i++) {
      final x = i;
      final y =
          size.height * 0.5 +
          sin((i / size.width * 4 * pi) + (animationValue * 2 * pi)) * 15;
      path.lineTo(x, y);
    }

    path.lineTo(size.width, size.height);
    path.lineTo(0, size.height);
    path.close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
