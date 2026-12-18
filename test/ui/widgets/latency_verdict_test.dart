import 'package:clash_sing_app/src/ui/widgets/mobile/latency_verdict.dart';
// fake_async 随 flutter_test 一起来（SDK 依赖），不单独声明
// ignore: depend_on_referenced_packages
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

/// 内核测速失败时会删掉这个节点的测速记录，界面拿到的是「没有记录」，和没测过分不出来。
/// 界面自己记住「刚才对哪一组发起了测速」：等内核的测速超时过了，这一组里仍然没有记录的
/// 节点就是测过但失败了，写「超时」。
///
/// 这些结论只属于「这一次连接 + 这个订阅」：连接状态或订阅一变就全部清掉。
void main() {
  final t0 = DateTime(2030, 1, 1, 12);
  late LatencyVerdicts v;
  final settle1 = LatencyVerdicts.settleFor(1);

  setUp(() => v = LatencyVerdicts()..useScope((1, true)));

  bool out(String group, {int time = 0, required Duration after}) =>
      v.timedOut(group, urlTestTime: time, now: t0.add(after));

  group('什么时候算超时', () {
    test('没发起过测速：没有记录就是没测过', () {
      expect(out('proxy', after: Duration.zero), isFalse);
    });

    test('发起测速后、内核的超时还没到：先不下结论（数字还在路上）', () {
      v.markTested('proxy', now: t0);
      expect(out('proxy', after: const Duration(seconds: 5)), isFalse);
      expect(out('proxy', after: const Duration(seconds: 15)), isFalse);
    });

    test('过了内核的超时仍然没有记录：超时', () {
      v.markTested('proxy', now: t0);
      expect(out('proxy', after: settle1), isTrue);
    });

    test('有记录的节点不算超时（延迟照常显示）', () {
      v.markTested('proxy', now: t0);
      expect(out('proxy', time: 1795000000, after: settle1), isFalse);
    });

    test('只对发起过测速的那一组下结论', () {
      v.markTested('proxy', now: t0);
      expect(out('other', after: settle1), isFalse);
    });

    test('结论只保留一段时间（从能下结论的那一刻算起）：很久以前测的不再算数', () {
      v.markTested('proxy', now: t0);
      expect(out('proxy', after: settle1 + LatencyVerdicts.keep - const Duration(seconds: 1)), isTrue);
      expect(out('proxy', after: settle1 + LatencyVerdicts.keep), isFalse);
    });

    test('节点很多、等待时间比保留时间还长：等够了照样写「超时」', () {
      v.markTested('proxy', nodeCount: 400, now: t0);
      final settle = LatencyVerdicts.settleFor(400);
      expect(settle, greaterThan(LatencyVerdicts.keep));
      expect(out('proxy', after: settle - const Duration(seconds: 1)), isFalse);
      expect(out('proxy', after: settle), isTrue);
      expect(out('proxy', after: settle + LatencyVerdicts.keep), isFalse);
    });

    test('等多久才下结论按节点数算：内核一批同时测 10 个、每个最多等 15 秒，节点多且都不通时后面的要排队', () {
      expect(LatencyVerdicts.settleFor(1), const Duration(seconds: 16));
      expect(LatencyVerdicts.settleFor(10), const Duration(seconds: 16));
      expect(LatencyVerdicts.settleFor(11), const Duration(seconds: 31));
      expect(LatencyVerdicts.settleFor(34), const Duration(seconds: 61));
      expect(LatencyVerdicts.settleFor(0), const Duration(seconds: 16));
    });

    test('节点多的组：还没轮到的节点在排队的时间里不算超时', () {
      v.markTested('proxy', nodeCount: 34, now: t0);
      expect(out('proxy', after: const Duration(seconds: 20)), isFalse);
      expect(out('proxy', after: const Duration(seconds: 60)), isFalse);
      expect(out('proxy', after: const Duration(seconds: 61)), isTrue);
    });
  });

  group('结论只属于这一次连接和这个订阅', () {
    test('断开了：所有分组的结论都清掉（不管这时屏幕上是哪一页、哪一组），重连后不带着上一条连接的「超时」', () {
      v.markTested('a', now: t0);
      v.markTested('b', now: t0);
      expect(out('a', after: settle1), isTrue);
      v.useScope((1, false));
      v.useScope((1, true));
      expect(out('a', after: settle1), isFalse);
      expect(out('b', after: settle1), isFalse);
    });

    test('换了订阅：上一个订阅的结论不带过来（分组同名也不带）', () {
      v.markTested('proxy', now: t0);
      expect(out('proxy', after: settle1), isTrue);
      v.useScope((2, true));
      expect(out('proxy', after: settle1), isFalse);
    });

    test('同一次连接、同一个订阅再说一遍：不清', () {
      v.markTested('proxy', now: t0);
      v.useScope((1, true));
      expect(out('proxy', after: settle1), isTrue);
    });
  });

  group('通知界面重画', () {
    test('到了能下结论的时候通知一次；结论到期的时候再通知一次（页面不停在「超时」上）', () {
      fakeAsync((async) {
        var ticks = 0;
        v.markTested('proxy', settleAfter: const Duration(seconds: 16));
        v.tick.addListener(() => ticks++);
        async.elapse(const Duration(seconds: 15));
        expect(ticks, 0);
        async.elapse(const Duration(seconds: 1));
        expect(ticks, 1);
        async.elapse(LatencyVerdicts.keep - const Duration(seconds: 1));
        expect(ticks, 1);
        async.elapse(const Duration(seconds: 1));
        expect(ticks, 2);
      });
    });

    test('发起测速的那一刻通知一次：上一次的「超时」马上撤下，不等新的结论', () {
      fakeAsync((async) {
        var ticks = 0;
        v.tick.addListener(() => ticks++);
        v.markTested('proxy', settleAfter: const Duration(seconds: 16));
        expect(ticks, 1);
      });
    });

    test('清掉以后，排着的通知不再来', () {
      fakeAsync((async) {
        var ticks = 0;
        v.markTested('proxy', settleAfter: const Duration(seconds: 16));
        v.tick.addListener(() => ticks++);
        v.useScope((1, false));
        async.elapse(const Duration(hours: 1));
        expect(ticks, 0);
      });
    });

    test('撤下一组的估算：这一组马上不算超时，通知一次，排着的通知不再来', () {
      fakeAsync((async) {
        var ticks = 0;
        v.markTested('proxy', now: t0, settleAfter: const Duration(seconds: 16));
        expect(out('proxy', after: const Duration(seconds: 16)), isTrue, reason: '前提：有估算');
        v.tick.addListener(() => ticks++);
        v.clearTested('proxy');
        expect(out('proxy', after: const Duration(seconds: 16)), isFalse);
        expect(ticks, 1);
        async.elapse(const Duration(hours: 1));
        expect(ticks, 1);
      });
    });

    test('撤下估算不动别的组', () {
      v.markTested('other', now: t0);
      v.clearTested('proxy');
      expect(out('other', after: settle1), isTrue);
    });

    test('同一组又测了一次：按新的这一次算，旧的那一次不再通知', () {
      fakeAsync((async) {
        var ticks = 0;
        v.markTested('proxy', settleAfter: const Duration(seconds: 16));
        async.elapse(const Duration(seconds: 10));
        v.markTested('proxy', settleAfter: const Duration(seconds: 16));
        v.tick.addListener(() => ticks++);
        async.elapse(const Duration(seconds: 10));
        expect(ticks, 0);
        async.elapse(const Duration(seconds: 6));
        expect(ticks, 1);
      });
    });
  });

  /// 逐个测速时，内核对每个节点单独回答「通 / 不通」：不通的马上记下，不用等整组的估算时间。
  group('单个节点测不通', () {
    bool nodeOut(String node, {int time = 0, required Duration after, String group = 'proxy'}) =>
        v.timedOut(group, urlTestTime: time, node: node, now: t0.add(after));

    test('记下以后马上算超时，不管哪一组、等没等够', () {
      v.markNodeFailed('node-a', now: t0);
      expect(nodeOut('node-a', after: Duration.zero), isTrue);
      expect(nodeOut('node-a', after: Duration.zero, group: '@home/proxy'), isTrue);
      expect(nodeOut('node-b', after: Duration.zero), isFalse);
    });

    test('有记录（后来测通了）就不算超时', () {
      v.markNodeFailed('node-a', now: t0);
      expect(nodeOut('node-a', time: 1795000000, after: Duration.zero), isFalse);
    });

    test('只保留一段时间', () {
      v.markNodeFailed('node-a', now: t0);
      expect(nodeOut('node-a', after: LatencyVerdicts.keep - const Duration(seconds: 1)), isTrue);
      expect(nodeOut('node-a', after: LatencyVerdicts.keep), isFalse);
    });

    /// 内核到点没有回答时，上一次测通的记录还在：记下失败时把它的时间一起记下。
    group('记下失败时内核里还留着上一次的记录', () {
      const old = 1795000000;

      test('仍是那一条记录：算超时；时间不同的新记录：不算；记录没了：仍算', () {
        v.markNodeFailed('node-a', recordTime: old, now: t0);
        expect(nodeOut('node-a', time: old, after: Duration.zero), isTrue, reason: '旧记录遮住了「超时」');
        expect(nodeOut('node-a', time: old + 1, after: Duration.zero), isFalse, reason: '新测通的记录被当成了超时');
        expect(nodeOut('node-a', after: Duration.zero), isTrue, reason: '内核删掉旧记录以后「超时」没了');
      });

      test('失败到期以后：三种记录都不算超时', () {
        v.markNodeFailed('node-a', recordTime: old, now: t0);
        expect(nodeOut('node-a', time: old, after: LatencyVerdicts.keep - const Duration(seconds: 1)), isTrue);
        for (final time in [0, old, old + 1]) {
          expect(nodeOut('node-a', time: time, after: LatencyVerdicts.keep), isFalse, reason: '记录时间 $time');
        }
      });

      test('重新测之前清掉、换连接或订阅：照常显示内核的记录', () {
        v.markNodeFailed('node-a', recordTime: old, now: t0);
        v.clearNodes(['node-a']);
        expect(nodeOut('node-a', time: old, after: Duration.zero), isFalse);
        v.markNodeFailed('node-a', recordTime: old, now: t0);
        v.useScope((2, true));
        expect(nodeOut('node-a', time: old, after: Duration.zero), isFalse);
      });

      test('整组估算不受影响：有记录的节点不算超时', () {
        v.markTested('proxy', now: t0);
        v.markNodeFailed('node-a', recordTime: old, now: t0);
        expect(nodeOut('node-b', time: old, after: settle1), isFalse);
        expect(nodeOut('node-a', time: old + 1, after: settle1), isFalse);
      });
    });

    test('逐个测速没有测通，和整组估算分得开', () {
      v.markTested('proxy', now: t0);
      bool failed(String node, {int time = 0}) => v.nodeFailed(node, urlTestTime: time, now: t0.add(settle1));
      expect(nodeOut('node-a', after: settle1), isTrue, reason: '前提：估算写了「超时」');
      expect(failed('node-a'), isFalse, reason: '只是估算，却当成逐个测速没有测通');
      v.markNodeFailed('node-a', recordTime: 100, now: t0);
      expect(failed('node-a'), isTrue);
      expect(failed('node-a', time: 100), isTrue, reason: '发起测速时的旧记录遮住了结论');
      expect(failed('node-a', time: 101), isFalse, reason: '之后测通了');
      expect(failed('node-b'), isFalse);
    });

    test('重新测之前清掉：上一次的「超时」马上撤下', () {
      v.markNodeFailed('node-a', now: t0);
      v.clearNodes(['node-a']);
      expect(nodeOut('node-a', after: Duration.zero), isFalse);
    });

    test('换连接或订阅时一起清掉', () {
      v.markNodeFailed('node-a', now: t0);
      v.useScope((1, false));
      expect(nodeOut('node-a', after: Duration.zero), isFalse);
    });

    test('记下时通知一次，到期再通知一次；清掉以后不再通知', () {
      fakeAsync((async) {
        var ticks = 0;
        v.tick.addListener(() => ticks++);
        v.markNodeFailed('node-a');
        expect(ticks, 1);
        async.elapse(LatencyVerdicts.keep);
        expect(ticks, 2);
        v.markNodeFailed('node-b');
        v.clearNodes(['node-b']);
        final before = ticks;
        async.elapse(const Duration(hours: 1));
        expect(ticks, before);
      });
    });
  });
}
