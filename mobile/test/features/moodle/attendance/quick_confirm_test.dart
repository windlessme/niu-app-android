import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:niu_mobile/features/moodle/attendance/attendance_result_screen.dart';

void main() {
  test('the confirm countdown comes from the page', () {
    expect(quickConfirmWait('確認 QR code 簽到\n請等待 3 秒後確認簽到。'), 3);
    expect(quickConfirmWait('現在可以確認簽到。'), isNull);
  });

  test('confirm presses only the page\'s enabled 確認簽到', () {
    final result = Process.runSync('node', [
      '-e',
      '''
const assert = require('node:assert/strict');
let clicks = 0;
const confirm = {innerText: ' 確認簽到 ', disabled: true, click: () => clicks++};
const other = {innerText: '確認定位並簽到', disabled: false, click: () => { throw new Error('wrong button'); }};
global.document = {querySelectorAll: () => [other, confirm]};
const press = ${jsonEncode(quickConfirmScript)};
assert.equal(eval(press), 'waiting');
assert.equal(clicks, 0);
confirm.disabled = false;
assert.equal(eval(press), 'clicked');
assert.equal(clicks, 1);
document.querySelectorAll = () => [other];
assert.equal(eval(press), 'waiting');
''',
    ]);
    expect(result.exitCode, 0, reason: '${result.stderr}');
  });

  test('the page check reports the confirm button', () {
    final result = Process.runSync('node', [
      '-e',
      '''
const assert = require('node:assert/strict');
const confirm = {innerText: '確認簽到', disabled: true};
global.location = {href: 'https://euni.niu.edu.tw/local/niuattendancequick/qrcheckin.php'};
global.document = {
  querySelector: () => ({innerText: '請等待 3 秒後確認簽到。'}),
  querySelectorAll: s => s === 'button,input[type="submit"]' ? [confirm] : [],
};
const state = () => JSON.parse(eval(${jsonEncode(attendanceInspectScript)}));
assert.deepEqual(state().confirm, {disabled: true});
confirm.disabled = false;
assert.deepEqual(state().confirm, {disabled: false});
document.querySelectorAll = () => [];
assert.equal(state().confirm, null);
''',
    ]);
    expect(result.exitCode, 0, reason: '${result.stderr}');
  });
}
