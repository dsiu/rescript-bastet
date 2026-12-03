open Bastet_Interface

@@ocaml.text(" Note: `float` is not a fully law abiding member of Additive.Semigroup,
    Multiplicative.Semigroup, Semiring, Division_Ring, and Euclidean_Ring, and any
    abstractions dependent on these, due to potential arithmetic overflows and
    floating point precision issues ")

let approximately_equal: (~tolerance: float, float, float) => bool = (~tolerance, a, b) =>
  tolerance >= 0.0 && (a == b || Math.abs(a -. b) <= tolerance)

module Additive = {
  module Magma: MAGMA with type t = float = {
    type t = float

    let append = \"+."
  }

  module Medial_Magma: MEDIAL_MAGMA with type t = float = Magma

  module Semigroup: SEMIGROUP with type t = float = {
    include Magma
  }

  module Monoid: MONOID with type t = float = {
    include Semigroup

    let empty = 0.0
  }

  module Quasigroup: QUASIGROUP with type t = float = {
    include Magma
  }

  module Medial_Quasigroup: MEDIAL_QUASIGROUP with type t = float = {
    include Medial_Magma
  }

  module Loop: LOOP with type t = float = {
    include Quasigroup

    let empty = 0.0
  }

  module Group: GROUP with type t = float = {
    include Monoid

    let inverse = \"*."(-1.0, ...)
  }

  module Abelian_Group: ABELIAN_GROUP with type t = float = {
    include Group
  }
}

module Multiplicative = {
  module Magma: MAGMA with type t = float = {
    type t = float

    let append = \"*."
  }

  module Medial_Magma: MEDIAL_MAGMA with type t = float = Magma

  module Semigroup: SEMIGROUP with type t = float = {
    include Magma
  }

  module Monoid: MONOID with type t = float = {
    include Semigroup

    let empty = 1.0
  }

  module Quasigroup: QUASIGROUP with type t = float = {
    include Magma
  }

  module Medial_Quasigroup: MEDIAL_QUASIGROUP with type t = float = {
    include Medial_Magma
  }

  module Loop: LOOP with type t = float = {
    include Quasigroup

    let empty = 1.0
  }
}

module Subtractive = {
  module Magma: MAGMA with type t = float = {
    type t = float

    let append = \"-."
  }

  module Medial_Magma: MEDIAL_MAGMA with type t = float = Magma

  module Quasigroup: QUASIGROUP with type t = float = {
    include Magma
  }

  module Medial_Quasigroup: MEDIAL_QUASIGROUP with type t = float = {
    include Medial_Magma
  }
}

module Divisive = {
  module Magma: MAGMA with type t = float = {
    type t = float

    let append = \"/."
  }

  module Medial_Magma: MEDIAL_MAGMA with type t = float = Magma

  module Quasigroup: QUASIGROUP with type t = float = {
    include Magma
  }

  module Medial_Quasigroup: MEDIAL_QUASIGROUP with type t = float = {
    include Medial_Magma
  }
}

module Eq: EQ with type t = float = {
  type t = float

  let eq = (a, b) => a == b || (Float.isNaN(a) && Float.isNaN(b))
}

module Ord: ORD with type t = float = {
  include Eq

  let compare = (a, b) =>
    if a < b {
      #less_than
    } else if a > b {
      #greater_than
    } else if a == b {
      #equal_to
    } else if Float.isNaN(a) {
      if Float.isNaN(b) {
        #equal_to
      } else {
        #greater_than
      }
    } else {
      #less_than
    }
}

module Bounded: BOUNDED with type t = float = {
  include Ord

  let top = Float.Constants.maxValue

  and bottom = -.Float.Constants.maxValue
}

module Show: SHOW with type t = float = {
  type t = float

  let show = Float.toString(_)
}

module Semiring: SEMIRING with type t = float = {
  type t = float

  let add = \"+."

  let zero = 0.0

  let multiply = \"*."

  let one = 1.0
}

module Ring: RING with type t = float = {
  include Semiring

  let subtract = \"-."
}

module Commutative_Ring: COMMUTATIVE_RING with type t = float = {
  include Ring
}

module Division_Ring: DIVISION_RING with type t = float = {
  include Ring

  let reciprocal = a => 1.0 /. a
}

module Euclidean_Ring: EUCLIDEAN_RING with type t = float = {
  include Commutative_Ring

  let degree = _ => 1

  let divide = \"/."

  let modulo = (_, _) => 0.0
}

module Field: FIELD with type t = float = {
  include Euclidean_Ring

  include (Division_Ring: DIVISION_RING with type t := t)
}

module Infix = {
  module Additive = {
    include Bastet_Infix.Magma(Additive.Magma)
  }

  module Multiplicative = {
    include Bastet_Infix.Magma(Multiplicative.Magma)
  }

  include Bastet_Infix.Eq(Eq)
  include Bastet_Infix.Ord(Ord)
  include Bastet_Infix.Euclidean_Ring(Euclidean_Ring)
}
