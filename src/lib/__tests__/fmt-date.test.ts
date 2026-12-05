import { afterEach, describe, expect, it } from "vitest";
import { fmtDate } from "../fmt";

const originalTimezone = process.env.TZ;
afterEach(() => {
  if (originalTimezone === undefined) delete process.env.TZ;
  else process.env.TZ = originalTimezone;
});

describe("report calendar dates", () => {
  it.each(["America/Toronto", "America/Los_Angeles", "UTC"])(
    "keeps PostgreSQL date-only values on the same day in %s", (timezone) => {
      process.env.TZ = timezone;
      expect(fmtDate("2026-12-05")).toBe("2026-12-05");
      expect(fmtDate("2024-02-29")).toBe("2024-02-29");
    }
  );

  it("still renders actual timestamps in the local timezone", () => {
    process.env.TZ = "America/Toronto";
    expect(fmtDate("2026-12-05T02:00:00Z")).toBe("2026-12-04");
  });

  it("retains the empty and invalid-value display behavior", () => {
    expect(fmtDate(null)).toBe("—");
    expect(fmtDate("")).toBe("—");
    expect(fmtDate("invalid-date")).toBe("invalid-date");
  });
});
