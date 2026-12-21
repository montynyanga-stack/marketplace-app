import 'package:flutter/material.dart';

// Terms, Privacy Policy and Community Rules. Keep this in step with what the
// app really does. Last updated 21 December 2026.

class _S {
  final String h;
  final String b;
  const _S(this.h, this.b);
}

const _terms = <_S>[
  _S('1. About Savanna',
      "Savanna is a marketplace app for Zambia. It helps buyers and sellers find each other, chat and arrange deals. Unless a payment goes through the app, the sale is between the buyer and the seller, and Savanna is not a party to it."),
  _S('2. Launch Access',
      "Savanna is free to use during the launch period. This is a limited-time offer. We may start charging for some features, such as boosted listings, shop plans or verification, and we will tell you before any charge begins."),
  _S('3. Your account',
      "You must be 18 or older. Give true information and keep your password private. One person, one account. We may ask you to confirm a Zambian mobile number (Airtel, MTN or Zamtel) with a code. You are responsible for what happens on your account."),
  _S('4. Selling rules',
      "Only sell items you own and are allowed to sell. Use your own clear photos and honest descriptions and prices. Do not list items that are illegal, stolen, fake or dangerous (see the Community Rules). We may remove any listing and suspend any account that breaks these rules."),
  _S('5. Seller location is required',
      "To reduce scams, sellers must switch on location on their phone. Savanna reads the seller's location automatically when needed. If location is off, you cannot sell. Buyers see only your general area, not your exact position. We explain why before your phone asks for permission."),
  _S('6. Verification',
      "Verification is optional. A seller sends a copy of their NRC as a PDF and takes a selfie in the app so we can judge credibility. The blue tick is given only after we approve. The verification fee is ZMW 20 and is paid only after we have received your documents and approved you. The fee is not refunded once you are verified. We use your documents only to check who you are, and we delete them right after our decision. We keep only your verified or not-verified status. The tick is not a guarantee about any deal."),
  _S('7. Payments and delivery',
      "There are two ways to pay. Option 1, pay through the app with mobile money: when this is available, the money is held and released to the seller only after you confirm delivery. Option 2, pay the seller directly: the seller confirms that the money has arrived, and only then does the rider hand over the package. Do not send money to anyone before one of these steps. Riders are independent. We may keep a record of orders, confirmations and payouts to help settle disputes."),
  _S('8. Fees',
      "Using Savanna is free during Launch Access. When the app processes a payment for you, we keep 1% of the amount. Verification costs ZMW 20. We may add seller subscriptions or paid boosts later, with notice. Prices shown in the app are in Zambian Kwacha (ZMW)."),
  _S('9. Refer and earn',
      "You earn ZMW 1 when someone you refer creates an account with a valid Zambian mobile number and logs in on a new device. You can withdraw when your balance reaches ZMW 20. You add your mobile money or bank details and we approve them. To stop fake referrals we record the device and network details used to create an account, and a device that has already created an account cannot earn a referral again. We may hold, cancel or reverse rewards that look fake, and close accounts that cheat. We may change or end the programme with notice."),
  _S('10. Reports and enforcement',
      "Use the 3-dot menu on a post to report a seller. We review reports and may remove content, limit features or suspend accounts. Repeated or serious breaches may lead to a permanent ban."),
  _S('11. Your content',
      "You keep ownership of your photos and posts. You give Savanna permission to store and show them in the app so the service can work."),
  _S('12. Our responsibility',
      "Savanna is provided as it is. We work to keep it safe and available, but we cannot promise it will always work or that every user is honest. We are not responsible for what users say or sell, or for losses from deals made outside the protections described above. Nothing here removes rights you have under Zambian law."),
  _S('13. Changes and law',
      "We may update these terms and will tell you in the app. Using Savanna after a change means you accept it. These terms are governed by the laws of Zambia."),
  _S('14. Contact',
      "Use Support in the app to send a complaint or question. We read every message."),
];

const _privacy = <_S>[
  _S('What we collect',
      "Account details (name, email, mobile number). Your profile, listings, photos, comments and messages. For sellers, your location. Device and network details (such as device identifier and IP address) to keep accounts safe and to stop fake referrals. Payout details (mobile money number or bank) if you join Refer and earn. Basic usage information so the app works well."),
  _S('Why we use it',
      "To run the app, show your listings, deliver messages and notifications, prevent scams and fraud, process payments and referral rewards, give support, and improve Savanna."),
  _S('Location',
      "Sellers must keep location on. We use it to confirm a seller is a real person in a real place. Other users see your general area only."),
  _S('Verification documents',
      "Your NRC PDF and selfie are used only so we can check who you are. We delete them right after we decide. We keep only whether you are verified. Do not send anything else."),
  _S('Devices and IP addresses',
      "When you create an account we record the device and network details. We use them as a security check, mainly the device, because many people share one mobile network. They are kept only as long as needed to prevent fraud."),
  _S('Who can see your data',
      "Other users see your name, photo, area, listings and what you post. Your messages are visible only to you and the person you chat with. We do not sell your personal data. We use trusted service providers such as hosting, database, notification and payment companies, and in future advertising partners, and they may handle data for us. We may share data when the law requires it."),
  _S('How long we keep it',
      "We keep your account data while your account is active. Fraud and referral records are kept as long as needed for safety. You can ask us to delete your account."),
  _S('Your rights',
      "You can ask to see, correct or delete your data through Support in the app. We follow the data protection laws of Zambia."),
  _S('Children',
      "Savanna is only for people aged 18 and over."),
  _S('Security',
      "We protect data with sensible safeguards, but no system is perfectly secure. Never share your password or the codes we send you."),
  _S('Changes',
      "If we change this policy we will tell you in the app."),
];

const _rules = <_S>[
  _S('Be respectful', "No insults, threats, harassment, hate speech or bullying. Disagree politely."),
  _S('Be honest', "Real photos, true descriptions and fair prices. No fake listings, no bait-and-switch."),
  _S('No scams', "Never ask anyone to pay before delivery outside the protected options. Never ask for a code, PIN or password. Report anyone who does."),
  _S('Not allowed on Savanna', "Weapons, drugs, stolen goods, counterfeit or fake products, wildlife products, adult content, fake documents, and anything illegal in Zambia."),
  _S('Stay safe', "Meet in busy public places, check the item before you pay, and use a rider for delivery. Trust your instincts."),
  _S('Keep it peaceful', "No spam, no repeated posts, no advertising unrelated things. Respect other people's privacy and do not share their details."),
  _S('Report problems', "Use the 3-dot menu on a post to report a seller, or contact Support. Breaking these rules can lead to removal of posts or a ban."),
];

class LegalScreen extends StatelessWidget {
  final int initial;
  const LegalScreen({super.key, this.initial = 0});

  Widget page(List<_S> items, {String? note}) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
      children: [
        if (note != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(note, style: const TextStyle(fontSize: 12.5, color: Colors.grey)),
          ),
        for (final s in items) ...[
          Text(s.h, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(s.b, style: const TextStyle(fontSize: 14.5, height: 1.45)),
          const SizedBox(height: 18),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      initialIndex: initial,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Terms and rules'),
          bottom: const TabBar(tabs: [
            Tab(text: 'Terms'),
            Tab(text: 'Privacy'),
            Tab(text: 'Rules'),
          ]),
        ),
        body: TabBarView(children: [
          page(_terms, note: 'Last updated 21 December 2026'),
          page(_privacy, note: 'Last updated 21 December 2026'),
          page(_rules),
        ]),
      ),
    );
  }
}
