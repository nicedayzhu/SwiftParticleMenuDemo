import assert from "node:assert/strict";
import test from "node:test";
import { SerialWorkQueue } from "./serial-work-queue.mjs";

test("serial queue preserves write/build order and reports queued work", async () => {
  const queue = new SerialWorkQueue();
  const events = [];
  let active = 0;
  let maximumActive = 0;
  const run = (name, delay) => queue.enqueue(async () => {
    active += 1;
    maximumActive = Math.max(maximumActive, active);
    events.push(`start:${name}`);
    await new Promise((resolve) => setTimeout(resolve, delay));
    events.push(`end:${name}`);
    active -= 1;
    return name;
  });

  const [first, second, third] = await Promise.all([
    run("preview", 20),
    run("generate", 1),
    run("save", 1)
  ]);

  assert.equal(maximumActive, 1);
  assert.deepEqual(events, [
    "start:preview", "end:preview",
    "start:generate", "end:generate",
    "start:save", "end:save"
  ]);
  assert.deepEqual(
    [first.queue.position, second.queue.position, third.queue.position],
    [1, 2, 3]
  );
  assert.equal(second.queue.waited, true);
});

test("serial queue continues after a failed job", async () => {
  const queue = new SerialWorkQueue();
  await assert.rejects(queue.enqueue(async () => {
    throw new Error("expected");
  }));
  const result = await queue.enqueue(async () => "generated");
  assert.equal(result.value, "generated");
  assert.equal(result.queue.position, 1);
});
