import 'package:flutter/material.dart';

import '../../shared/shared.dart';

/// The two end-of-term questionnaires on ccsys.
enum Questionnaire {
  teaching(
    '教師教學評量',
    '每門課的教學反應問卷',
    Icons.rate_review_rounded,
    NiuHue.green,
    '/Qnr/',
  ),
  assistant(
    '教學助理問卷',
    '有教學助理的課程，填寫對教學助理的回饋',
    Icons.support_agent_rounded,
    NiuHue.teal,
    '/TAQnr/',
  );

  const Questionnaire(
    this.title,
    this.description,
    this.icon,
    this.hue,
    this.root,
  );
  final String title, description;
  final IconData icon;
  final NiuHue hue;

  /// The site's folder; the school links it in mixed case.
  final String root;

  bool allows(Uri u) =>
      u.scheme == 'https' &&
      u.port == 443 &&
      u.userInfo.isEmpty &&
      u.host == 'ccsys.niu.edu.tw' &&
      u.path.toLowerCase().startsWith(root.toLowerCase());
}
