/// Small referral rules, kept apart so they can be tested.
/// The database enforces them too.
const minimumWithdrawal = 20;

bool isZambianMobile(String input) =>
    RegExp(r'^(260|0)?[79][5-7][0-9]{7}$')
        .hasMatch(input.replaceAll(RegExp(r'[^0-9]'), ''));

bool canWithdraw(int balance, {required bool approved}) =>
    approved && balance >= minimumWithdrawal;

String maskAccount(String value) => value.length <= 3
    ? '•••'
    : '••••••${value.substring(value.length - 3)}';
