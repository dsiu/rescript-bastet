module FloatField: {
  type t = float
} = Bastet.Float.Field

module ArrayListTraversable: {
  type t<'a> = array<'a>
  type applicative_t<'a> = list<'a>
} = Bastet.Functors.ArrayF.List.Traversable

module ArrayOptionTraversable: {
  type t<'a> = array<'a>
  type applicative_t<'a> = option<'a>
} = Bastet.Functors.ArrayF.Option.Traversable

module ArrayArrayTraversable: {
  type t<'a> = array<'a>
  type applicative_t<'a> = array<'a>
} = Bastet.Functors.ArrayF.Array.Traversable

module ListArrayTraversable: {
  type t<'a> = list<'a>
  type applicative_t<'a> = array<'a>
} = Bastet.Functors.ListF.Array.Traversable

module ListOptionTraversable: {
  type t<'a> = list<'a>
  type applicative_t<'a> = option<'a>
} = Bastet.Functors.ListF.Option.Traversable

module ListListTraversable: {
  type t<'a> = list<'a>
  type applicative_t<'a> = list<'a>
} = Bastet.Functors.ListF.List.Traversable

module OptionListTraversable: {
  type t<'a> = option<'a>
  type applicative_t<'a> = list<'a>
} = Bastet.Functors.OptionF.List.Traversable

module OptionArrayTraversable: {
  type t<'a> = option<'a>
  type applicative_t<'a> = array<'a>
} = Bastet.Functors.OptionF.Array.Traversable

module OptionOptionTraversable: {
  type t<'a> = option<'a>
  type applicative_t<'a> = option<'a>
} = Bastet.Functors.OptionF.Option.Traversable

module ListAlternative: {
  type t<'a> = list<'a>
} = Bastet.List.Alternative

module OptionAlternative: {
  type t<'a> = option<'a>
} = Bastet.Option.Alternative

module type TraversalTypes = {
  type t<'a>
  type applicative_t<'a>
}

module type StateTraversals = {
  module TSL: TraversalTypes
  module TSR: TraversalTypes
}

module GenericStateChecks = (T: Bastet.Interface.TRAVERSABLE_F, State: Bastet.Interface.TYPE) => {
  module Traversable = Bastet.Functions.Traversable(T)
  module Map = Traversable.Internal.Map_Accum(State, T)
  module Scan = Traversable.Scan(State)
  module MapLeft = T(Map.SL.Applicative)
  module MapRight = T(Map.SR.Applicative)
  module ScanLeft = T(Scan.MA.SL.Applicative)
  module ScanRight = T(Scan.MA.SR.Applicative)

  module MapTypes: StateTraversals
    with type TSL.t<'a> = MapLeft.t<'a>
    and type TSR.t<'a> = MapRight.t<'a>
    and type TSL.applicative_t<'a> = Traversable.Internal.state<State.t, 'a>
    and type TSR.applicative_t<'a> = Traversable.Internal.state<State.t, 'a> = Map

  module ScanTypes: StateTraversals
    with type TSL.t<'a> = ScanLeft.t<'a>
    and type TSR.t<'a> = ScanRight.t<'a>
    and type TSL.applicative_t<'a> = Traversable.Internal.state<State.t, 'a>
    and type TSR.applicative_t<'a> = Traversable.Internal.state<State.t, 'a> = Scan.MA
}

module ArrayScans = Bastet.Functors.ArrayF.Functions.Travsersable
module ListScans = Bastet.Functors.ListF.Functions.Travsersable

module CollectionStateChecks = (
  T: Bastet.Interface.TRAVERSABLE_F,
  State: Bastet.Interface.TYPE,
) => {
  module ArrayMap = ArrayScans.Internal.Map_Accum(State, T)
  module ArrayMapLeft = T(ArrayMap.SL.Applicative)
  module ArrayMapRight = T(ArrayMap.SR.Applicative)
  module ArrayScan = ArrayScans.Scan(State)

  module ArrayMapTypes: StateTraversals
    with type TSL.t<'a> = ArrayMapLeft.t<'a>
    and type TSR.t<'a> = ArrayMapRight.t<'a>
    and type TSL.applicative_t<'a> = ArrayScans.Internal.state<State.t, 'a>
    and type TSR.applicative_t<'a> = ArrayScans.Internal.state<State.t, 'a> = ArrayMap

  module ArrayScanTypes: StateTraversals
    with type TSL.t<'a> = array<'a>
    and type TSR.t<'a> = array<'a>
    and type TSL.applicative_t<'a> = ArrayScans.Internal.state<State.t, 'a>
    and type TSR.applicative_t<'a> = ArrayScans.Internal.state<State.t, 'a> = ArrayScan.MA

  module ListMap = ListScans.Internal.Map_Accum(State, T)
  module ListMapLeft = T(ListMap.SL.Applicative)
  module ListMapRight = T(ListMap.SR.Applicative)
  module ListScan = ListScans.Scan(State)

  module ListMapTypes: StateTraversals
    with type TSL.t<'a> = ListMapLeft.t<'a>
    and type TSR.t<'a> = ListMapRight.t<'a>
    and type TSL.applicative_t<'a> = ListScans.Internal.state<State.t, 'a>
    and type TSR.applicative_t<'a> = ListScans.Internal.state<State.t, 'a> = ListMap

  module ListScanTypes: StateTraversals
    with type TSL.t<'a> = list<'a>
    and type TSR.t<'a> = list<'a>
    and type TSL.applicative_t<'a> = ListScans.Internal.state<State.t, 'a>
    and type TSR.applicative_t<'a> = ListScans.Internal.state<State.t, 'a> = ListScan.MA
}

module ArrayIntState: StateTraversals
  with type TSL.t<'a> = array<'a>
  and type TSR.t<'a> = array<'a>
  and type TSL.applicative_t<'a> = ArrayScans.Internal.state<int, 'a>
  and type TSR.applicative_t<'a> = ArrayScans.Internal.state<
    int,
    'a,
  > = Bastet.Functors.ArrayF.Int.Functions.Scan.MA

module ArrayFloatState: StateTraversals
  with type TSL.t<'a> = array<'a>
  and type TSR.t<'a> = array<'a>
  and type TSL.applicative_t<'a> = ArrayScans.Internal.state<float, 'a>
  and type TSR.applicative_t<'a> = ArrayScans.Internal.state<
    float,
    'a,
  > = Bastet.Functors.ArrayF.Float.Functions.Scan.MA

module ListIntState: StateTraversals
  with type TSL.t<'a> = list<'a>
  and type TSR.t<'a> = list<'a>
  and type TSL.applicative_t<'a> = ListScans.Internal.state<int, 'a>
  and type TSR.applicative_t<'a> = ListScans.Internal.state<
    int,
    'a,
  > = Bastet.Functors.ListF.Int.Functions.Scan.MA

module ListFloatState: StateTraversals
  with type TSL.t<'a> = list<'a>
  and type TSR.t<'a> = list<'a>
  and type TSL.applicative_t<'a> = ListScans.Internal.state<float, 'a>
  and type TSR.applicative_t<'a> = ListScans.Internal.state<
    float,
    'a,
  > = Bastet.Functors.ListF.Float.Functions.Scan.MA
