module Stdlib_Date = Date
module Stdlib_Float = Float

open! Bastet

open RescriptMocha.Mocha
open BsJsverify.Verify.Arbitrary
open BsJsverify.Verify.Property
open BsChai.Expect.Expect
open BsChai.Expect.Combos.End

let max_timestamp = 8640000000000000.0
// The medial law sums four timestamps. This bound keeps every partial sum valid.
let law_bound = max_timestamp /. 4.0
let arb_law_date = smap(
  Stdlib_Date.fromTime,
  Stdlib_Date.getTime,
  ~newShow=date => date->Stdlib_Date.getTime->Stdlib_Float.toString,
  arb_float(-.law_bound, law_bound),
)

describe("Date", () => {
  describe("Medial Magma", () => {
    module V = Verify.Compare.Medial_Magma(Date.Medial_Magma, Date.Eq)
    property4(
      "should satisfy bicommutativity",
      arb_law_date,
      arb_law_date,
      arb_law_date,
      arb_law_date,
      V.bicommutativity,
    )
  })
  describe("Semigroup", () => {
    module V = Verify.Compare.Semigroup(Date.Semigroup, Date.Eq)
    property3(
      "should satisfy associativity on representable sums",
      arb_law_date,
      arb_law_date,
      arb_law_date,
      V.associativity,
    )

    it("should reject associativity when only one grouping overflows", () => {
      let check_boundary = (edge, step) => {
        let a = Stdlib_Date.fromTime(edge)
        let b = Stdlib_Date.fromTime(step)
        let c = Stdlib_Date.fromTime(-.step)
        let append = Date.Semigroup.append
        let left = append(append(a, b), c)->Stdlib_Date.getTime
        let right = append(a, append(b, c))->Stdlib_Date.getTime
        let inside = Stdlib_Date.fromTime(edge -. step)
        (Stdlib_Float.isNaN(left), right, V.associativity(a, b, c), V.associativity(inside, b, c))
      }
      to_be(
        ((true, max_timestamp, false, true), (true, -.max_timestamp, false, true)),
        expect((check_boundary(max_timestamp, 1.0), check_boundary(-.max_timestamp, -1.0))),
        ...
      )
    })
  })
  describe("Monoid", () => {
    module V = Verify.Compare.Monoid(Date.Monoid, Date.Eq)
    property1("should satisfy identity", arb_date, V.identity)

    it("should distinguish valid boundary dates from an invalid identity result", () => {
      module InvalidAppend = {
        include Date.Monoid
        let append = (_, _) => Stdlib_Date.fromTime(Stdlib_Float.Constants.nan)
      }
      module Bad = Verify.Compare.Monoid(InvalidAppend, Date.Eq)
      let min_date = Stdlib_Date.fromTime(-.max_timestamp)
      let max_date = Stdlib_Date.fromTime(max_timestamp)
      to_be((true, true, false), expect((
        V.identity(min_date),
        V.identity(max_date),
        Bad.identity(max_date),
      )), ...)
    })
  })
  describe("Eq", () => {
    module V = Verify.Eq(Date.Eq)
    property1("should satisfy reflexivity", arb_date, V.reflexivity)
    property2("should satisfy symmetry", arb_date, arb_date, V.symmetry)
    property3("should satisfy transitivity", arb_date, arb_date, arb_date, V.transitivity)
  })
  describe("Ord", () => {
    module V = Verify.Ord(Date.Ord)
    property1("should satisfy reflexivity", arb_date, V.reflexivity)
    property2("should satisfy antisymmetry", arb_date, arb_date, V.antisymmetry)
    property3("should satisfy transitivity", arb_date, arb_date, arb_date, V.transitivity)

    it("orders invalid dates last and treats distinct invalid dates as equal", () => {
      let minimum = Stdlib_Date.fromTime(-.max_timestamp)
      let maximum = Stdlib_Date.fromTime(max_timestamp)
      let invalid = Stdlib_Date.fromTime(Stdlib_Float.Constants.nan)
      let overflow = Date.Magma.append(maximum, Stdlib_Date.fromTime(1.0))
      to_be(
        ((#less_than, #less_than, #greater_than, #equal_to), (false, true, true), (true, true, true)),
        expect((
          (Date.Ord.compare(minimum, maximum), Date.Ord.compare(maximum, invalid),
            Date.Ord.compare(invalid, maximum), Date.Ord.compare(invalid, overflow)),
          (Date.Eq.eq(maximum, invalid), Date.Eq.eq(invalid, overflow), Date.Ord.eq(invalid, overflow)),
          (V.reflexivity(invalid), V.antisymmetry(maximum, invalid),
            V.transitivity(minimum, maximum, invalid)),
        )),
        ...
      )
    })
  })
})
