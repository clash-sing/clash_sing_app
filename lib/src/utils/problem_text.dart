import 'dart:ui';

/// 「复制问题」的文字：把失败的说明、对应的帮助页和要点写成一段，贴给 AI 就能问。
///
/// 只有中文和英文，和官网的帮助页一样；繁体中文的界面用中文。文字和帮助页讲的是同一件事，
/// 帮助页改了，这里要一起改。
///
/// [page] 是帮助页的页名，[url] 是它的地址；[message] 是界面上写的那一句，末尾的句号去掉。
/// 没有写过这一页的文字时是 null。
String? problemText(
  Locale locale, {
  required String page,
  required String url,
  required String message,
  required String version,
}) {
  final zh = locale.languageCode == 'zh';
  final text = (zh ? _zh : _en)[page];
  if (text == null) return null;
  final said = message.replaceFirst(RegExp(r'[。.]$'), '');
  return zh
      ? '我在用 Clash Sing（安卓代理客户端，sing-box 内核）v$version，${text.symptom(said)}，怎么办？\n'
            '先读官方帮助：$url 。打不开就告诉我，不要猜。\n'
            '要点：${text.facts}\n'
            '不要让我把订阅链接发给你，也不要叫我用订阅转换网站：链接里有我的账号信息。'
      : 'I’m using Clash Sing (Android proxy client, sing-box core) v$version. ${text.symptom(said)} What should I do?\n'
            'Read the official help first: $url . If you can’t open it, tell me instead of guessing.\n'
            'Key facts: ${text.facts}\n'
            'Do not ask me to send you the subscription link, and do not suggest subscription converter websites: the link contains my account information.';
}

/// [text] 是不是 [problemText] 写的那段话：按固定的开头认，前后的空白不算。
bool isProblemText(String text) {
  final trimmed = text.trim();
  return trimmed.startsWith('我在用 Clash Sing（') || trimmed.startsWith('I’m using Clash Sing (');
}

typedef _Text = ({String Function(String said) symptom, String facts});

final Map<String, _Text> _zh = {
  'subscription-failed': (
    symptom: (said) => '添加或更新订阅时写着「$said」',
    facts:
        '「链接失效」「链接找不到」「链接已失效」「链接被拒绝访问」「链接返回」加一个数字，都指订阅服务器拒绝了这个地址，或者找不到它，订阅到期也会这样；'
        '「内容不是订阅」或「返回的内容里读不出节点」指地址打得开，但里面没有 Clash Sing 认识的节点。'
        '这两种都要先登录服务商的网站，看订阅有没有到期，再重新复制订阅链接，有几种格式就选 Clash。'
        '写「订阅里没有能用的节点」「部分节点配置有错」或「订阅的配置有错」时不同：内容读到了，但 Clash Sing 用不了。'
        '链接没有错，不用重新复制，联系服务商，等他们改好订阅再更新。'
        '写「选中的节点配置有错，原来的内容还在。换一个节点后再更新」时，叫我在「节点」页换一个节点，再更新一次；写了代理组的名字时，在那个代理组里换。连接以后才能换节点，这种情况更新前不用断开。'
        '别的情况，更新前先断开 Clash Sing，更新好再连接。'
        '只写「更新失败」或「保存失败」、没有原因时，也先断开再试一次。'
        '写「服务器出错」或「请求太频繁」时，过几分钟再试，不要连着点。'
        '写「订阅下载失败，请稍后重试」，而贴的确实是网址时，可能是下载中途断开，或者服务器没有正常回应：过几分钟再试，还不行就联系服务商。'
        '写「证书问题」时，先核对设备的日期和时间，再试一次；'
        '还这样，就联系服务商。'
        '就算提示里写着可以打开「允许不安全连接」，也不要叫我打开：别人可能拿到我的订阅链接，或者换掉里面的节点。',
  ),
  'server-no-response': (
    symptom: (said) => '添加或更新订阅时写着「$said」',
    facts:
        'Clash Sing 最长等大约 20 秒，订阅服务器没有回应，添加时写「服务器没有回应」，更新时写「超时」。'
        '原因可能是设备的网络、订阅服务器，或者这个地址在我这里打不开。'
        '先断开 Clash Sing 再试，然后换一个网络试。'
        '还不行，而旧节点能用，就连上再更新一次。'
        '都不行，向服务商要备用的订阅地址。'
        '写「连不上服务器」时，还要核对网址有没有写错。',
  ),
  'not-a-subscription-link': (
    symptom: (said) => '添加订阅时写着「$said」',
    facts:
        'Clash Sing 要 https:// 或 http:// 开头的订阅链接。'
        'ss://、vmess://、vless://、trojan://、hysteria2:// 开头的只是一个节点，现在不能添加，不要叫我找别的入口添加它。'
        '要向服务商要订阅链接，有几种格式就选 Clash。'
        '如果我贴的本来就是网址，看开头有没有漏掉 https://，冒号是不是中文的「：」，前面有没有多出来的字。'
        '写「订阅下载失败，请稍后重试」时，多半也是贴的不是网址，再点没有用。',
  ),
};

final Map<String, _Text> _en = {
  'subscription-failed': (
    symptom: (said) => 'When I add or update a subscription, it says “$said”.',
    facts:
        '“link no longer valid”, “Link not found”, “Access denied” or “The server returned” followed by a number means the subscription server refused this address or could not find it; '
        'an expired subscription also causes this. '
        '“not a subscription” or “No proxies could be read from the response” means the address opens, but it has no nodes that Clash Sing recognizes. '
        'For both, first sign in to the provider’s website and check whether the subscription has expired, then copy the subscription link again; '
        'if there are several formats, choose Clash. '
        '“no usable proxies in the subscription”, “some proxies are misconfigured or unsupported” or “the subscription’s config has errors” is different: the content was read, but Clash Sing cannot use it. '
        'The link is fine, so do not tell me to copy it again; '
        'contact the provider, and update after they fix the subscription. '
        'If it says “the selected proxy is misconfigured, so the previous version was kept. Switch to another, then update”, tell me to pick another proxy on the “Proxies” page and update again; if it names a group, pick one in that group. Proxies can only be switched while connected, so do not disconnect before updating in this case. '
        'In all other cases, disconnect Clash Sing before updating, and connect again after. '
        'If it only says “Update failed” or “Couldn’t save” with no reason, also disconnect and try again. '
        'If it says “server error” or “Too many requests”, wait a few minutes before trying again, and do not keep tapping. '
        'If it says “Failed to download the subscription. '
        'Try again later.” and I did paste a web address, the download may have been cut off, or the server did not respond properly: try again in a few minutes, and contact the provider if it still fails. '
        'If it says “certificate problem”, check the device’s date and time first and try again; '
        'if it still happens, contact the provider. '
        'Even if the message suggests turning on “Allow insecure connections”, do not tell me to turn it on: someone else could get my subscription link, or replace the nodes in it.',
  ),
  'server-no-response': (
    symptom: (said) => 'When I add or update a subscription, it says “$said”.',
    facts:
        'Clash Sing waits up to about 20 seconds; '
        'if the subscription server has not answered, it says “The server didn’t respond” when adding and “timed out” when updating. '
        'The cause may be the device’s network, the subscription server, or an address that does not open from where I am. '
        'Disconnect Clash Sing and try again, then try another network. '
        'If that fails and the old nodes still work, connect and update once more. '
        'If nothing works, ask the provider for a backup subscription address. '
        'If it says “can’t reach the server”, also check the address for mistakes.',
  ),
  'not-a-subscription-link': (
    symptom: (said) => 'When I add a subscription, it says “$said”.',
    facts:
        'Clash Sing needs a subscription link that starts with https:// or http://. A link that starts with ss://, vmess://, vless://, trojan:// or hysteria2:// is only one node; '
        'for now it cannot be added, so do not tell me to look for another way to add it. '
        'Get the subscription link from the provider; '
        'if there are several formats, choose Clash. '
        'If I did paste a web address, check whether https:// is missing at the start, whether the colon is the full-width one used in Chinese text, and whether there is extra text before the address. '
        '“Failed to download the subscription. '
        'Try again later.” usually also means that what I pasted is not a web address, and tapping again does not help.',
  ),
};
