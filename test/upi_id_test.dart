import 'package:finpilot_ai/core/upi_id.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('IDs made for shops and for people are told apart', () {
    const cases = {
      'paytmqr1abc@ptys': UpiOwner.shop,
      'paytm.s1abcd@pty': UpiOwner.shop,
      'bharatpe.9000000demo': UpiOwner.shop,
      'q100000000@ybl': UpiOwner.shop,
      'gpay-11100000@okbizaxis': UpiOwner.shop,
      'demo.rzp@axisbank': UpiOwner.shop,
      'demoshop@ybl': UpiOwner.shop,
      '9000000001@ybl': UpiOwner.person,
      '9000000001-2@axl': UpiOwner.person,
      'demo.person@oksbi': UpiOwner.person,
      'demoperson1@okicic': UpiOwner.person, // cut short
      'demoperson1@demobank': UpiOwner.unknown,
      '12ab34cd@ybl': UpiOwner.unknown,
      '': UpiOwner.unknown,
    };
    cases.forEach((id, owner) => expect(upiOwner(id), owner, reason: id));
  });
}
