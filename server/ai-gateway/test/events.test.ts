import { describe, expect, it } from "vitest";
import { parseEvents } from "../src/events";

describe("parseEvents", () => {
  it("keeps only known events and caps counts", () => {
    const batch = parseEvents({ day: "2026-10-13", appVersion: "1.0.0", counts: { entry_created: 5, pet_name_콩이: 1, paywall_shown: 99999, dose_completed: -1 } });
    expect(batch.counts).toEqual([["entry_created", 5], ["paywall_shown", 1000]]);
  });

  it("rejects malformed day or version", () => {
    expect(() => parseEvents({ day: "yesterday", appVersion: "1.0.0", counts: {} })).toThrow();
    expect(() => parseEvents({ day: "2026-10-13", appVersion: "1.0.0; drop", counts: {} })).toThrow();
  });
});
