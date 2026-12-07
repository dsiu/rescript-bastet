open Bastet_Interface

module Function = Bastet_Function

let (const, flip) = {
  open Function
  (const, flip)
}

and id = {
  open Function.Category
  id
}

and \"<." = Function.Infix.\"<."
and \">." = Function.Infix.\">."

module Monoid = (M: MONOID) => {
  module I = Bastet_Infix.Magma(M)

  let power: (M.t, int) => M.t = (x, p) => {
    open I
    let rec go = p =>
      switch p {
      | p if p <= 0 => M.empty
      | p if p == 1 => x
      | p if mod(p, 2) == 0 =>
        let x' = go(p / 2)
        \"<:>"(x', x')
      | _ =>
        let x' = go(p / 2)
        \"<:>"(\"<:>"(x', x'), x)
      }

    go(p)
  }

  and guard: (bool, M.t) => M.t = (p, a) => p ? a : M.empty
}

module Functor = (F: FUNCTOR) => {
  let void: F.t<'a> => F.t<unit> = fa => F.map(_ => const((), ()), fa)

  and void_right: ('a, F.t<'b>) => F.t<'a> = (a, fb) => F.map(x => const(a, x), fb)

  and void_left: (F.t<'a>, 'b) => F.t<'b> = (fa, b) => F.map(x => const(b, x), fa)

  and flap: (F.t<'a => 'b>, 'a) => F.t<'b> = (fs, a) => F.map(f => f(a), fs)
}

module Apply = (A: APPLY) => {
  module I = Bastet_Infix.Apply(A)
  open I

  let apply_first: (A.t<'a>, A.t<'b>) => A.t<'a> = (a, b) => \"<$>"(x => const(x, _), a)->\"<*>"(b)

  and apply_second: (A.t<'a>, A.t<'b>) => A.t<'b> = (a, b) => \"<$>"(const(id, _), a)->\"<*>"(b)

  and apply_both: (A.t<'a>, A.t<'b>) => A.t<('a, 'b)> = (a, b) =>
    \"<*>"(\"<$>"(a' => b' => (a', b'), a), b)

  and lift2: (('a, 'b) => 'c, A.t<'a>, A.t<'b>) => A.t<'c> = (f, a, b) =>
    \"<*>"(\"<$>"(x => f(x, _), a), b)

  and lift3: (('a, 'b, 'c) => 'd, A.t<'a>, A.t<'b>, A.t<'c>) => A.t<'d> = (f, a, b, c) =>
    \"<*>"(\"<*>"(\"<$>"(x => y => f(x, y, _), a), b), c)

  and lift4: (('a, 'b, 'c, 'd) => 'e, A.t<'a>, A.t<'b>, A.t<'c>, A.t<'d>) => A.t<'e> = (
    f,
    a,
    b,
    c,
    d,
  ) => \"<*>"(\"<*>"(\"<*>"(\"<$>"(x => y => z => f(x, y, z, _), a), b), c), d)

  and lift5: (
    ('a, 'b, 'c, 'd, 'e) => 'f,
    A.t<'a>,
    A.t<'b>,
    A.t<'c>,
    A.t<'d>,
    A.t<'e>,
  ) => A.t<'f> = (f, a, b, c, d, e) =>
    \"<*>"(\"<*>"(\"<*>"(\"<*>"(\"<$>"(w => x => y => z => f(w, x, y, z, _), a), b), c), d), e)

  module Infix = {
    let \"<*" = apply_first

    and \"*>" = apply_second
  }
}

module Apply' = (A: APPLY, T: TYPE) => {
  module F = Function.Apply({
    type t = T.t
  })

  module F' = Function.Apply({
    type t = A.t<T.t>
  })

  module Apply_F = Apply(F)
  module Apply_A = Apply(A)

  let apply_const: (A.t<T.t> => A.t<'a>, A.t<T.t>) => A.t<T.t> = (f, x) =>
    F'.apply(y => Apply_A.apply_first(y, _), f)(x)

  let apply_first: (T.t => A.t<'a>, T.t => A.t<'b>, T.t) => A.t<'a> = (f, g, x) =>
    Apply_F.lift2(Apply_A.apply_first, f, g)(x)

  and apply_second: (T.t => A.t<'a>, T.t => A.t<'b>, T.t) => A.t<'b> = (f, g, x) =>
    Apply_F.lift2(Apply_A.apply_second, f, g)(x)

  and apply_both: (T.t => A.t<'a>, T.t => A.t<'b>, T.t) => A.t<('a, 'b)> = (f, g, x) =>
    Apply_F.lift2(Apply_A.apply_both, f, g)(x)
}

module Applicative = (A: APPLICATIVE) => {
  module I = Bastet_Infix.Apply(A)

  let liftA1: ('a => 'b, A.t<'a>) => A.t<'b> = (f, fa) => {
    open I
    \"<*>"(A.pure(f), fa)
  }

  and when_: (bool, A.t<unit>) => A.t<unit> = (p, fa) => p ? fa : A.pure()

  and unless: (bool, A.t<unit>) => A.t<unit> = (p, fa) => !p ? fa : A.pure()
}

module Monad = (M: MONAD) => {
  module I = Bastet_Infix.Monad(M)
  module A = Applicative(M)

  let flatten: M.t<M.t<'a>> => M.t<'a> = m => {
    open I
    \">>="(m, id)
  }

  and compose_kliesli: ('a => M.t<'b>, 'b => M.t<'c>, 'a) => M.t<'c> = (f, g, a) => {
    open I
    \">>="(f(a), g)
  }

  and compose_kliesli_flipped: ('b => M.t<'c>, 'a => M.t<'b>, 'a) => M.t<'c> = (f, g, a) => {
    open I
    \"=<<"(f, g(a))
  }

  and if_m: (M.t<bool>, M.t<'a>, M.t<'a>) => M.t<'a> = (p, t, f) => {
    open I
    \">>="(p, p' => p' ? t : f)
  }

  and liftM1: ('a => 'b, M.t<'a>) => M.t<'b> = (f, fa) => {
    open I
    \">>="(fa, fa' => M.pure(f(fa')))
  }

  and ap: (M.t<'a => 'b>, M.t<'a>) => M.t<'b> = (f, fa) => {
    open I
    \">>="(f, f' => \">>="(fa, fa' => M.pure(f'(fa'))))
  }

  and when_: (M.t<bool>, M.t<unit>) => M.t<unit> = (p, fa) => {
    open I
    \">>="(p, p' => A.when_(p', fa))
  }

  and unless: (M.t<bool>, M.t<unit>) => M.t<unit> = (p, fa) => {
    open I
    \">>="(p, p' => A.unless(p', fa))
  }
}

module Foldable = (F: FOLDABLE) => {
  module Semigroup = (S: SEMIGROUP) => {
    module Endo = Bastet_Endo

    module FM = F.Fold_Map_Any(Endo.Monoid)
    module I = Bastet_Infix.Magma(S)

    let surround_map: (~delimiter: S.t, 'a => S.t, F.t<'a>) => S.t = (~delimiter, f, fa) => {
      open I
      let joined = a => Endo.Endo(m => \"<:>"(\"<:>"(delimiter, f(a)), m))
      let Endo.Endo(fn) = FM.fold_map(joined, fa)
      fn(delimiter)
    }

    let surround: (~delimiter: S.t, F.t<'a>) => S.t = (~delimiter, fa) =>
      surround_map(~delimiter, id, fa)
  }

  module Monoid = (M: MONOID) => {
    module FM = F.Fold_Map(M)
    module I = Bastet_Infix.Magma(M)

    type acc = {
      init: bool,
      acc: M.t,
    }

    let fold: F.t<M.t> => M.t = FM.fold_map(id, _)

    and intercalate_map: (~separator: M.t, 'a => M.t, F.t<'a>) => M.t = (~separator, f, xs) => {
      let go = (acc, x) =>
        switch acc {
        | {init: true, acc: _} => {init: false, acc: f(x)}
        | {init: false, acc: acc'} =>
          open I
          {init: false, acc: \"<:>"(\"<:>"(acc', separator), f(x))}
        }

      F.fold_left(go, {init: true, acc: M.empty}, xs).acc
    }

    let intercalate: (~separator: M.t, F.t<M.t>) => M.t = (~separator, xs) => {
      let go = (acc, x) =>
        switch acc {
        | {init: true, acc: _} => {init: false, acc: x}
        | {init: false, acc: acc'} =>
          open I
          {init: false, acc: \"<:>"(\"<:>"(acc', separator), x)}
        }

      F.fold_left(go, {init: true, acc: M.empty}, xs).acc
    }
  }

  module Applicative = (A: APPLICATIVE) => {
    module Fn = Apply(A)

    let traverse': ('a => A.t<'b>, F.t<'a>) => A.t<unit> = (f, fa) => {
      // ORIG:
      // F.fold_right(\"<."(Fn.apply_second, f), A.pure(), fa)
      let c = f->\">."(x => Fn.apply_second(x, _))
      let c' = (x, y) => c(x)(y)
      F.fold_right(c', A.pure(), fa)
    }
    let sequence': F.t<A.t<'a>> => A.t<unit> = fa => traverse'(id, fa)
  }

  module Plus = (P: PLUS) => {
    let one_of: F.t<P.t<'a>> => P.t<'a> = fa => F.fold_right((a, b) => P.alt(a, b), P.empty, fa)
  }

  module Monad = (M: MONAD) => {
    module I = Bastet_Infix.Monad(M)

    let fold_monad: (('a, 'b) => M.t<'a>, 'a, F.t<'b>) => M.t<'a> = (f, a, fa) => {
      open I
      F.fold_left((acc, x) => \">>="(acc, flip(f, x, _)), M.pure(a), fa)
    }
  }
}

module Traversable = (T: TRAVERSABLE_F) => {
  module Internal = {
    type accum<'s, 'a> = {
      accum: 's,
      value: 'a,
    }

    type state<'s, 'a> = 's => accum<'s, 'a>

    let apply_state: (state<'s, 'a>, 's) => accum<'s, 'a> = (s, a) => s(a)

    module State_Left = (Type: TYPE) => {
      module Functor: FUNCTOR with type t<'a> = state<Type.t, 'a> = {
        type t<'a> = state<Type.t, 'a>

        let map_x = (f, k) =>
          s =>
            switch apply_state(k, s) {
            | {accum: s1, value: a} => {accum: s1, value: f(a)}
            }
        let map = (f, k) => map_x(f, k)
      }

      module Apply: APPLY with type t<'a> = state<Type.t, 'a> = {
        include Functor

        let apply_x = (f, x) =>
          s =>
            switch apply_state(f, s) {
            | {accum: s1, value: f'} =>
              switch apply_state(x, s1) {
              | {accum: s2, value: x'} => {accum: s2, value: f'(x')}
              }
            }
        let apply = (f, x) => apply_x(f, x)
      }

      module Applicative: APPLICATIVE with type t<'a> = state<Type.t, 'a> = {
        include Apply

        let pure_x = (a, s) => {accum: s, value: a}
        let pure = x => pure_x(x, _)
      }
    }

    module State_Right = (Type: TYPE) => {
      module Functor: FUNCTOR with type t<'a> = state<Type.t, 'a> = {
        type t<'a> = state<Type.t, 'a>

        let map_x = (f, k) =>
          s =>
            switch apply_state(k, s) {
            | {accum: s1, value: a} => {accum: s1, value: f(a)}
            }

        let map = (f, k) => map_x(f, k)
      }

      module Apply: APPLY with type t<'a> = state<Type.t, 'a> = {
        include Functor

        let apply_x = (f, x) =>
          s =>
            switch apply_state(x, s) {
            | {accum: s1, value: x'} =>
              switch apply_state(f, s1) {
              | {accum: s2, value: f'} => {accum: s2, value: f'(x')}
              }
            }

        let apply = (f, x) => apply_x(f, x)
      }

      module Applicative: APPLICATIVE with type t<'a> = state<Type.t, 'a> = {
        include Apply

        let pure_x = (a, s) => {accum: s, value: a}
        let pure = a => pure_x(a, _)
      }
    }

    module Map_Accum = (Type: TYPE, T: TRAVERSABLE_F) => {
      module SL = State_Left({
        type t = Type.t
      })

      module SR = State_Right({
        type t = Type.t
      })

      module TSL = T(SL.Applicative)
      module TSR = T(SR.Applicative)

      let map_accum_left: (('s, 'a) => accum<'s, 'b>, 's, TSL.t<'a>) => accum<'s, TSL.t<'b>> = (
        f,
        s,
        xs,
      ) => apply_state(TSL.traverse(a => s' => f(s', a), xs), s)

      and map_accum_right: (('s, 'a) => accum<'s, 'b>, 's, TSR.t<'a>) => accum<'s, TSR.t<'b>> = (
        f,
        s,
        xs,
      ) => apply_state(TSR.traverse(a => s' => f(s', a), xs), s)
    }
  }

  module Scan = (Type: TYPE) => {
    module MA = Internal.Map_Accum(
      {
        type t = Type.t
      },
      T,
    )

    let scan_left: (('b, 'a) => 'b, 'b, MA.TSL.t<'a>) => MA.TSL.t<'b> = (f, init, xs) =>
      MA.map_accum_left((b, a) => {
        let b' = f(b, a)
        {accum: b', value: b'}
      }, init, xs).value

    and scan_right: (('a, 'b) => 'b, 'b, MA.TSR.t<'a>) => MA.TSR.t<'b> = (f, init, xs) =>
      MA.map_accum_right((b, a) => {
        let b' = f(a, b)
        {accum: b', value: b'}
      }, init, xs).value
  }
}

module Infix = {
  module Apply = (A: APPLY) => {
    module Functions = Apply(A)

    let \"<*" = Functions.apply_first

    and \"*>" = Functions.apply_second
  }

  module Monad = (M: MONAD) => {
    module Functions = Bastet_Infix.Monad(M)

    let (\">=>", \"<=<") = {
      open Functions
      (\">=>", \"<=<")
    }
  }

  module Void = (F: FUNCTOR) => {
    module Functions = Functor(F)

    let \"$>" = Functions.void_left

    and \"<$" = Functions.void_right

    and \"<@>" = Functions.flap
  }
}
