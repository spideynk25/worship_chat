import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/colors.dart';

/// Keeps authentication forms centered while allowing short windows to scroll.
class AuthFormViewport extends StatelessWidget {
  final Widget child;

  const AuthFormViewport({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: child,
        ),
      ),
    );
  }
}

/// Shared responsive shell for Login, Registration, and Password Reset screens.
/// On wide desktop windows (`>= 880x500` available height), renders an editorial
/// split showcase next to a crisp glass form card; on mobile and short windows,
/// falls back cleanly to a scrollable centered form card.
class DesktopAuthShell extends StatelessWidget {
  final String backgroundAsset;
  final String showcaseTagline;
  final String showcaseTitle;
  final String showcaseSubtitle;
  final Widget formChild;

  const DesktopAuthShell({
    super.key,
    required this.backgroundAsset,
    required this.showcaseTagline,
    required this.showcaseTitle,
    required this.showcaseSubtitle,
    required this.formChild,
  });

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final usableHeight = size.height - MediaQuery.viewInsetsOf(context).bottom;
    final showSplitDesktop = size.width >= 880 && usableHeight >= 500;

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: Image.asset(
              backgroundAsset,
              fit: BoxFit.cover,
            ),
          ),
          if (showSplitDesktop)
            Positioned.fill(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        const Color(0xFF0A0812).withValues(alpha: 0.78),
                        const Color(0xFF150E1E).withValues(alpha: 0.86),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (showSplitDesktop)
            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 32,
                    vertical: 24,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 960),
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFF120F1D).withValues(alpha: 0.82),
                        borderRadius: BorderRadius.circular(32),
                        border: Border.all(
                          color: tabColor.withValues(alpha: 0.35),
                          width: 1.3,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.65),
                            blurRadius: 40,
                            offset: const Offset(0, 18),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(31),
                        child: IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                flex: 11,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    Image.asset(
                                      backgroundAsset,
                                      fit: BoxFit.cover,
                                    ),
                                    DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [
                                            Colors.black.withValues(alpha: 0.15),
                                            Colors.black.withValues(alpha: 0.45),
                                            const Color(0xFF100D1B)
                                                .withValues(alpha: 0.94),
                                          ],
                                          stops: const [0.0, 0.55, 1.0],
                                        ),
                                      ),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.all(28),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisAlignment:
                                            MainAxisAlignment.end,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              color: tabColor
                                                  .withValues(alpha: 0.2),
                                              borderRadius:
                                                  BorderRadius.circular(18),
                                              border: Border.all(
                                                color: tabColor
                                                    .withValues(alpha: 0.45),
                                              ),
                                            ),
                                            child: Text(
                                              showcaseTagline,
                                              style: const TextStyle(
                                                color: Color(0xFFFF8DB8),
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: 1.1,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(height: 12),
                                          Text(
                                            showcaseTitle,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 28,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: -0.5,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            showcaseSubtitle,
                                            style: TextStyle(
                                              color: Colors.white
                                                  .withValues(alpha: 0.72),
                                              fontSize: 13.5,
                                              height: 1.4,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Expanded(
                                flex: 10,
                                child: Center(
                                  child: Padding(
                                    padding: const EdgeInsets.all(28),
                                    child: ConstrainedBox(
                                      constraints:
                                          const BoxConstraints(maxWidth: 420),
                                      child: formChild,
                                    ),
                                  ),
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
            )
          else
            AuthFormViewport(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24.0),
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 480),
                  padding: const EdgeInsets.all(25),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(35),
                    border: Border.all(color: tabColor, width: 2),
                  ),
                  child: formChild,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
