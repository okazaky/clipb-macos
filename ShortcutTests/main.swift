import AppKit
func test(_ name: String, _ inputs: [(Double, NSEvent.EventType, UInt16, NSEvent.ModifierFlags, Bool)], expected: Int) {
  var detector = CopyGesture()
  var hits = 0
  for (time, type, key, flags, held) in inputs {
    if detector.receive(type, key: key, flags: flags, repeated: held, at: time) { hits += 1 }
  }
  precondition(hits == expected, name)
  print("OK", name)
}
typealias Input = (Double, NSEvent.EventType, UInt16, NSEvent.ModifierFlags, Bool)
let c: Input = (1, .keyDown, 8, .command, false)
let next: Input = (1.21, .keyDown, 8, .command, false)
let up: Input = (1.08, .keyUp, 8, .command, false)
test("single copy", [c,up], expected: 0)
test("double copy", [c,up,next], expected: 1)
test("no keyUp delivered with Command", [c,next], expected: 1)
test("hold", [c, (1.12,.keyDown,8,.command,true),up], expected: 0)
test("release Command", [c,up,(1.09,.flagsChanged,55,[],false),next], expected: 0)
test("intervening key", [c,(1.1,.keyDown,9,.command,false),next], expected: 0)
test("other modifier", [c,(1.11,.keyDown,8,[.shift,.command],false),next], expected: 0)
test("too slow", [c,(1.51,.keyDown,8,.command,false)], expected: 0)
test("caps lock", [c,(1.2,.keyDown,8,[.command,.capsLock],false)], expected: 1)
test("triple", [c,next,(1.31,.keyDown,8,.command,false)], expected: 1)
test("plain C", [(1,.keyDown,8,[],false),next], expected: 0)
