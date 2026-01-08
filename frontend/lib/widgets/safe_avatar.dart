import 'package:flutter/material.dart';
import '../utils/initials.dart';

/// Widget hiển thị avatar an toàn với error handling
class SafeAvatar extends StatelessWidget {
  final String? avatarUrl;
  final String name;
  final double radius;
  final Color? backgroundColor;
  final Color? textColor;
  final int maxInitials;

  const SafeAvatar({
    super.key,
    this.avatarUrl,
    required this.name,
    this.radius = 25,
    this.backgroundColor,
    this.textColor,
    this.maxInitials = 2,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bgColor = backgroundColor ?? cs.primaryContainer;
    final txtColor = textColor ?? cs.onPrimaryContainer;

    // Nếu không có avatar URL, hiển thị placeholder
    if (avatarUrl == null || avatarUrl!.isEmpty) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: bgColor,
        child: Text(
          safeInitials(name, max: maxInitials),
          style: TextStyle(
            color: txtColor,
            fontWeight: FontWeight.w700,
            fontSize: radius * 0.5,
          ),
        ),
      );
    }

    // Có avatar URL, hiển thị với error handling
    return CircleAvatar(
      radius: radius,
      backgroundColor: bgColor,
      child: ClipOval(
        child: Image.network(
          avatarUrl!,
          fit: BoxFit.cover,
          width: radius * 2,
          height: radius * 2,
          errorBuilder: (context, error, stackTrace) {
            // Nếu lỗi load ảnh, hiển thị placeholder
            return Container(
              width: radius * 2,
              height: radius * 2,
              decoration: BoxDecoration(
                color: bgColor,
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Text(
                  safeInitials(name, max: maxInitials),
                  style: TextStyle(
                    color: txtColor,
                    fontWeight: FontWeight.w700,
                    fontSize: radius * 0.5,
                  ),
                ),
              ),
            );
          },
          loadingBuilder: (context, child, loadingProgress) {
            if (loadingProgress == null) return child;
            return Container(
              width: radius * 2,
              height: radius * 2,
              decoration: BoxDecoration(
                color: bgColor,
                shape: BoxShape.circle,
              ),
              child: Center(
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  value: loadingProgress.expectedTotalBytes != null
                      ? loadingProgress.cumulativeBytesLoaded / loadingProgress.expectedTotalBytes!
                      : null,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Widget hiển thị avatar dạng container (không phải CircleAvatar)
class SafeAvatarContainer extends StatelessWidget {
  final String? avatarUrl;
  final String name;
  final double size;
  final Color? backgroundColor;
  final Color? textColor;
  final int maxInitials;
  final BorderRadius? borderRadius;

  const SafeAvatarContainer({
    super.key,
    this.avatarUrl,
    required this.name,
    this.size = 50,
    this.backgroundColor,
    this.textColor,
    this.maxInitials = 2,
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bgColor = backgroundColor ?? cs.primaryContainer;
    final txtColor = textColor ?? cs.onPrimaryContainer;
    final radius = borderRadius ?? BorderRadius.circular(size / 2);

    // Nếu không có avatar URL, hiển thị placeholder
    if (avatarUrl == null || avatarUrl!.isEmpty) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: radius,
        ),
        child: Center(
          child: Text(
            safeInitials(name, max: maxInitials),
            style: TextStyle(
              color: txtColor,
              fontWeight: FontWeight.w700,
              fontSize: size * 0.4,
            ),
          ),
        ),
      );
    }

    // Có avatar URL, hiển thị với error handling
    return ClipRRect(
      borderRadius: radius,
      child: Image.network(
        avatarUrl!,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) {
          // Nếu lỗi load ảnh, hiển thị placeholder
          return Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: radius,
            ),
            child: Center(
              child: Text(
                safeInitials(name, max: maxInitials),
                style: TextStyle(
                  color: txtColor,
                  fontWeight: FontWeight.w700,
                  fontSize: size * 0.4,
                ),
              ),
            ),
          );
        },
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: radius,
            ),
            child: Center(
              child: CircularProgressIndicator(
                strokeWidth: 2,
                value: loadingProgress.expectedTotalBytes != null
                    ? loadingProgress.cumulativeBytesLoaded / loadingProgress.expectedTotalBytes!
                    : null,
              ),
            ),
          );
        },
      ),
    );
  }
}

