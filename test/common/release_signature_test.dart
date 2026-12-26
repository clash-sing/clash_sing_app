@TestOn('windows')
library;

import 'dart:convert';

import 'package:clash_sing_app/src/common/release_signature.dart';
import 'package:flutter_test/flutter_test.dart';

// 测试密钥：只用来生成下面的签名，私钥没有保留。签名的命令和 release.yml 里的一样。
const _modulus =
    'tIXEpLVaBMB/xf9EwGJoLNbbB4THxz8lg35fo3/ikH2CT+j+03zwSsOtDlLam9Joluo14A3snuGs8nRmyq1D/9WgvFkm5S+Q+Y0x'
    'Ecmu77BJo7OWuDPJ4x6qtc3d8yssfkQncufjMZCEkgvzAMQ3mm3An3jFsjSiMUbvTirte4DJ9AeJRMIL7cE5+tFAheBqQXEnbpeC'
    'ibWHWiejiGbA47/63RRlDG+p5f/L/CfKe9sAQDN05FanETSDq1VwcsipUpiuws3wbEa8uaKwturU/07BVQ/AYz/88c9gyglRjFka'
    'amKXJF1V4f0qteVyjSZRh8ofwmBXGvMB7MhqQligG28ekSenfPVUyu5lIEdpoMBSnoIPESpylI4rroJN0DU4uZvTU32aEp/tYvYN'
    '6NoH/abcOm5laeczal2us7Vo3hFE3iVtClHgknE8UbhuwysqmcS3cIpQiv9vEOZzrjdvb42RlO8uexkzwl992msNc0/ScXluQaY+'
    'rE+CQ1Jk2MU/';
const _signature =
    'N2bfKyQdhXXE1mqgUiF2oROp5bjq6ptt14+8Aky3axVemPFAyqqYfxOlpI1t2XPnL4HBm49AHMf0DP+86slOzdg9At8GziAKisUp'
    'LRMAQTUAFENvtkOsLnw+0qb4bP66x4x2y3vHB9wixa9gN32+4XgAXT54YjWs9GicK2gL/o+buVBGeQxdC+7PhbQGNAMtd3jB341n'
    'iX+lUDHZrOU9wjWxHqHAhFojExt5qkMlE5Y0v0wwx1oREV7fXjfz1ptXT0q88wbA01nhEsTqZq/IYru6077mUTga1QxrznEL+F4E'
    'ZDDujj4Kfv+P9hLXtnoqi1xjEyWOtZFHvq4u/3oEREHpWX8bduAH1eYl4IpxL+xLxSUVE9vHkPOrIunncVKhvqnPgiRA3BOwnUn1'
    'vrxRIVGnCtbMMj/NBNioroDMXAKcksniaHp7IzxN9dKgfKNeP+dRFqHc+aAenojF6SHXlkVAgajxf2ImwDbZA8VYYrNV4BYTdjPc'
    '1/pcQCf34y/L';

/// 另一把密钥对同一份内容的签名。
const _otherKeySignature =
    'TMSrTQgG148Ymwp9vIKA3C/pObOz8Q3/nDf9kpg37Tl12iPu79Y1lO8gS6jiVGDxRUfNFHbkg9zjVpboNU5Z/UK77qhL5iQE/V+R'
    'qRgcahtpG2QFS/a4zWcTbKr/AuhIAGMGS7a3paZqez4btAuKXGkCyj2+9KCdwCXl5SCHQ48OhjtBWfNAQb9f72BkYSLXE6OJIGwx'
    'ns893ycC331WdhZEhrujochYHHnDJkmtyaGPudjF9baw4/bd5OqHxd4xCz3T/+Lhes0V3D9z8d99HtTfSL2gyXeCWrgp8cZnAjwZ'
    'tlj/n2QiUSVipIsuRtnANHeTa92qd+2I/1kENXUkZr45dX9/yKw4oElIBSyrSzBdx4CdI8Hper/EwcVEs862JBccZVttBLu+dCJp'
    'VMvG80aWD/kBgZHP+7RzS/H1HYnijnuzTjxSQQ77A/THMV3ljIg8InLUmgIXDx80cP0bFlDPtuh5gWieNwqT/EKR9+P0ooqHKPmi'
    'o0Q/bLX9QMqe';

/// 同一把密钥，填充方式是 PKCS#1 v1.5。
const _pkcs1Signature =
    'IOD/7pxLr5/kRum0K0ZbtDuM9+5rLMMVi7EqatSYux3VkDLA++3dLUt6i8c0u2Y1+/7KcqHqGjeZL6bAKgr4FtKeZAJtrXTPl35C'
    'Bd4rv6+ld6M76lMCIwgRGCpFT18u+Knp47WrAwkHlTWl4unyU47ZjycedEx/RZ8fhRF9xXidVjKMttaQNHsVlNjp+d8i61uIm46b'
    'zg6VgQILxdH+d35RVVsHQUNdALTQxlPdiElJs/shNayiMashOPkq0mDIp4SwPdHqSWBYZMeVv8ayus2GrEq0cc2JegU0baQfF3n3'
    'p7Y097cYyKr6yOwPirQLmVolnLV9C3/Vki6+GizhcG5RuaabGzgCJGBQuF2h4aptPmjM2uD3b9tRiqzA3Sp30tMEbB5uUrSLLxfG'
    '1bUR3j5S9rIoVCjy5cNnLaMA8vOfnSkGvWF78Zhq1VCMJSbZiaId5b+p6sEJ1jwXYECicIWEz0SpAmbN08MTukPLY7amSo6ZVnCX'
    '31hE7l6eK5mF';

final _sums = utf8.encode('${'1'.padLeft(64, '0')}  ClashSing-Windows-v9.9.9-x64.exe\n');

bool _verify(List<int> content, List<int> signature) =>
    verifyReleaseSums(content, signature, modulus: base64.decode(_modulus));

void main() {
  test('发版密钥签的，内容没有改过：通过', () {
    expect(_verify(_sums, base64.decode(_signature)), isTrue);
  });

  test('内容改了一个字符：不通过', () {
    expect(_verify([..._sums]..[0] = 0x31, base64.decode(_signature)), isFalse);
  });

  test('签名改了一位：不通过', () {
    final signature = base64.decode(_signature);
    signature[100] ^= 1;
    expect(_verify(_sums, signature), isFalse);
  });

  test('别的密钥签的：不通过', () {
    expect(_verify(_sums, base64.decode(_otherKeySignature)), isFalse);
  });

  test('填充方式不是 PSS：不通过', () {
    expect(_verify(_sums, base64.decode(_pkcs1Signature)), isFalse);
  });

  test('签名是空的、被截短或后面多了内容：不通过', () {
    final signature = base64.decode(_signature);
    expect(_verify(_sums, const []), isFalse);
    expect(_verify(_sums, signature.sublist(0, 200)), isFalse);
    expect(_verify(_sums, [...signature, 0]), isFalse);
  });
}
