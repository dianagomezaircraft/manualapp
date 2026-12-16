import 'package:flutter/material.dart';

import '../../screens/claims/claim_type_screen.dart';
import '../../screens/claims/claims_list_screen.dart';
import '../../screens/contact_details_screen.dart';
import 'claims_widgets.dart';

void claimsP2Go(BuildContext context, ClaimsP2Tab from, ClaimsP2Tab to) {
  if (from == to) return;
  switch (to) {
    case ClaimsP2Tab.report:
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const ClaimTypeScreen()),
      );
      break;
    case ClaimsP2Tab.mine:
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const ClaimsListScreen()),
        (route) => route.isFirst,
      );
      break;
    case ClaimsP2Tab.contact:
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const ContactDetailsScreen()),
      );
      break;
  }
}
