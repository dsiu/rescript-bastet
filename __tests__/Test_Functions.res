open Bastet

open RescriptMocha.Mocha
open BsChai.Expect.Expect
open BsChai.Expect.Combos.End
open! Functors

describe("Functions", () =>
  describe("Traversable", () => {
    describe(
      "Array",
      () =>
        describe(
          "Scan",
          () => {
            let (scan_left, scan_right) = {
              open ArrayF.Int.Functions.Scan
              (scan_left, scan_right)
            }

            it("returns empty arrays for empty inputs", () =>
              to_be(([], []), expect((scan_left(\"+", 10, []), scan_right(\"+", 10, []))), ...)
            )

            describe(
              "scan_left",
              () =>
                it(
                  "should scan from the left",
                  () => {
                    to_be([1, 3, 6], expect(scan_left(\"+", 0, [1, 2, 3])))
                    to_be([9, 7, 4], expect(scan_left(\"-", 10, [1, 2, 3])))
                  },
                ),
            )
            describe(
              "scan_right",
              () =>
                it(
                  "should scan from the right (array)",
                  () => {
                    to_be([6, 5, 3], expect(scan_right(\"+", 0, [1, 2, 3])))
                    to_be([4, 5, 7], expect(scan_right(Function.flip(\"-", ...), 10, [1, 2, 3])))
                  },
                ),
            )
          },
        ),
    )
    describe(
      "List",
      () =>
        describe(
          "Scan",
          () => {
            let (scan_left, scan_right) = {
              open ListF.Int.Functions.Scan
              (scan_left, scan_right)
            }

            it("returns empty lists for empty inputs", () =>
              to_be(
                (list{}, list{}),
                expect((scan_left(\"+", 10, list{}), scan_right(\"+", 10, list{}))),
                ...
              )
            )

            describe(
              "scan_left",
              () =>
                it(
                  "should scan from the left",
                  () => {
                    to_be(list{1, 3, 6}, expect(scan_left(\"+", 0, list{1, 2, 3})))
                    to_be(list{9, 7, 4}, expect(scan_left(\"-", 10, list{1, 2, 3})))
                  },
                ),
            )
            describe(
              "scan_right",
              () =>
                it(
                  "should scan from the right (array)",
                  () => {
                    to_be(list{6, 5, 3}, expect(scan_right(\"+", 0, list{1, 2, 3})))
                    to_be(
                      list{4, 5, 7},
                      expect(scan_right(Function.flip(\"-", ...), 10, list{1, 2, 3})),
                    )
                  },
                ),
            )
          },
        ),
    )
  })
)
