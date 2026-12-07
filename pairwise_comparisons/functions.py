"""Shared functions for the preference experiments: repair semantics, pair
frequencies and their agreement with the Mallows posterior.

Preferences are DataFrames with columns assessor, top_item, bottom_item.
Notation of the paper (Section 5): P is the edge set of one assessor (an edge
(i, j) means i is preferred to j), P^+ its transitive closure, clc(P) = P^+,
and safe(P) = {(i, j) in P^+ \\ P | (j, i) not in P^+}, the pairs of
P^+ \\ P that connect two different strongly connected components (SCCs).
Repairs are maximal acyclic subsets R of P; cardinality-maximal repairs are
the complements of the minimum feedback arc sets (MFAS) of P. Deductions:
  inclusion-/cardinality-AR:  pairs in R^+ for every inclusion-/cardinality-
                              maximal repair R;
  inclusion-/cardinality-CAR: the corresponding AR deductions plus safe(P)
                              (Proposition 5 of the paper).
Repairs are computed with CP-SAT (Google OR-Tools).

    deduced = deduce_preferences(prefs, "CAR", "cardinality")
    freq = pair_frequencies(deduced)

Requires: networkx, pandas, ortools.
"""

import itertools

import networkx as nx
import pandas as pd
from ortools.sat.python import cp_model

COLUMNS = ["assessor", "top_item", "bottom_item"]


# ---- Repair semantics ----

def deduce_preferences(preferences, semantic, repair_type):
    """Deductions of all assessors; semantic is 'AR' or 'CAR', repair_type
    is 'cardinality' or 'inclusion'. Returns a DataFrame with the columns
    assessor, top_item, bottom_item."""
    if not set(COLUMNS).issubset(preferences.columns):
        raise ValueError(f"Preferences must contain the columns {COLUMNS}.")
    if semantic not in {"AR", "CAR"}:
        raise ValueError("semantic must be 'AR' or 'CAR'.")
    if repair_type not in {"cardinality", "inclusion"}:
        raise ValueError("repair_type must be 'cardinality' or 'inclusion'.")
    if preferences.empty:
        return pd.DataFrame(columns=COLUMNS)

    deduce = (cardinality_deduction if repair_type == "cardinality"
              else inclusion_deduction)
    parts = [deduce(group, semantic)
             for _, group in preferences.groupby("assessor")]
    return pd.concat(parts, ignore_index=True)


def _preference_graph(assessor_preferences):
    """Assessor id, distinct edges (top, bottom) and the directed graph."""
    if assessor_preferences["assessor"].nunique() != 1:
        raise ValueError("Input preferences must belong to a single assessor.")
    edges = list(dict.fromkeys(zip(assessor_preferences["top_item"],
                                   assessor_preferences["bottom_item"])))
    graph = nx.DiGraph()
    graph.add_edges_from(edges)
    return assessor_preferences["assessor"].iloc[0], edges, graph


def _closure(edges):
    """Edges of the transitive closure of a set of edges (P^+ for edges P).
    networkx adds a self-loop (u, u) for every item u on a cycle; these are
    never deduced (repairs are acyclic, and safe(P) excludes them)."""
    graph = nx.DiGraph()
    graph.add_edges_from(edges)
    return set(nx.transitive_closure(graph).edges())


def _cycle_edges(cycle):
    """The edges (u, v) along a cycle given as a list of nodes."""
    return [(cycle[i], cycle[(i + 1) % len(cycle)]) for i in range(len(cycle))]


def _as_frame(assessor_id, deduced_edges):
    frame = pd.DataFrame(sorted(deduced_edges),
                         columns=["top_item", "bottom_item"])
    frame.insert(0, "assessor", assessor_id)
    return frame


def _safe_pairs(edges):
    """safe(P) = {(i, j) in P^+ \\ P | (j, i) not in P^+}: the pairs that
    connect two different SCCs of P (Proposition 5)."""
    closure = _closure(edges)
    observed = set(edges)
    return {(u, v) for (u, v) in closure
            if (u, v) not in observed and (v, u) not in closure}


class _SolutionCollector(cp_model.CpSolverSolutionCallback):
    """Collects every solution (a list of 0/1 values) found by the solver."""

    def __init__(self, variables):
        super().__init__()
        self._variables = variables
        self.solutions = []

    def on_solution_callback(self):
        self.solutions.append([self.Value(v) for v in self._variables])


def _cardinality_repairs(edges, cycles):
    """All cardinality-maximal repairs R^C(P): for each minimum feedback arc
    set (MFAS) of P, the set of edges that remain. Every cycle must lose at
    least one edge."""
    model = cp_model.CpModel()
    removed = {edge: model.new_bool_var(f"remove_{edge[0]}_{edge[1]}")
               for edge in edges}
    for cycle in cycles:
        model.add_bool_or([removed[edge] for edge in _cycle_edges(cycle)])
    n_removed = sum(removed.values())

    model.minimize(n_removed)
    solver = cp_model.CpSolver()
    solver.solve(model)

    model.add(n_removed == int(solver.objective_value))
    model.clear_objective()
    collector = _SolutionCollector(list(removed.values()))
    enumerator = cp_model.CpSolver()
    enumerator.parameters.enumerate_all_solutions = True
    enumerator.solve(model, collector)

    return [{edge for edge, gone in zip(edges, solution) if gone == 0}
            for solution in collector.solutions]


def _cardinality_ar_edges(edges, cycles):
    """Cardinality-AR deductions: the intersection of R^+ over all
    cardinality-maximal repairs R."""
    repairs = _cardinality_repairs(edges, cycles)
    return set.intersection(*[_closure(repair) for repair in repairs])


def cardinality_deduction(assessor_preferences, semantic):
    """Cardinality-AR or cardinality-CAR deductions of one assessor. If P
    has no cycle, P is its own repair and both semantics deduce P^+."""
    assessor_id, edges, graph = _preference_graph(assessor_preferences)
    cycles = list(nx.simple_cycles(graph))
    if not cycles:
        return _as_frame(assessor_id, _closure(edges))

    deduced = _cardinality_ar_edges(edges, cycles)
    if semantic == "CAR":
        deduced |= _safe_pairs(edges)
    return _as_frame(assessor_id, deduced)


def _inclusion_ar_deducible(graph, cycles, source, target):
    """True if the pair (source, target) is inclusion-AR deducible, i.e. in
    R^+ for every inclusion-maximal repair R (paper, Section 5).

    The pair is NOT deducible iff some inclusion-minimal set of removed edges
    (a minimal feedback arc set) removes every path from source to target. A
    removed set is minimal iff every removed edge is the only removed edge of
    some cycle (z[c] = 1 marks such a cycle; otherwise the cycle loses >= 2).
    """
    model = cp_model.CpModel()
    big_m = graph.number_of_edges() + 1
    removed = {}
    on_cycles = {}
    z = [model.new_bool_var(f"z_{c}") for c in range(len(cycles))]

    for c, cycle in enumerate(cycles):
        for edge in _cycle_edges(cycle):
            if edge not in removed:
                removed[edge] = model.new_bool_var(f"x_{edge[0]}_{edge[1]}")
            on_cycles.setdefault(edge, []).append(c)
        lost = sum(removed[edge] for edge in _cycle_edges(cycle))
        model.add(lost >= 2 - z[c])
        model.add(lost <= 1 + big_m * (1 - z[c]))
    for edge, cycle_ids in on_cycles.items():
        model.add(sum(z[c] for c in cycle_ids) >= removed[edge])

    # Every path from source to target must lose at least one edge.
    for path in nx.all_simple_paths(graph, source=source, target=target):
        breakable = [removed[edge] for edge in itertools.pairwise(path)
                     if edge in removed]
        if not breakable:        # no edge of this path lies on a cycle
            return True
        model.add(sum(breakable) >= 1)

    status = cp_model.CpSolver().solve(model)
    return status not in (cp_model.OPTIMAL, cp_model.FEASIBLE)


def inclusion_deduction(assessor_preferences, semantic):
    """Inclusion-AR or inclusion-CAR deductions of one assessor. Inclusion-AR
    deductions are a subset of the cardinality-AR deductions, so only those
    pairs are checked."""
    assessor_id, edges, graph = _preference_graph(assessor_preferences)
    cycles = list(nx.simple_cycles(graph))
    if not cycles:
        return _as_frame(assessor_id, _closure(edges))

    deduced = {(top, bottom)
               for top, bottom in _cardinality_ar_edges(edges, cycles)
               if _inclusion_ar_deducible(graph, cycles, top, bottom)}
    if semantic == "CAR":
        deduced |= _safe_pairs(edges)
    return _as_frame(assessor_id, deduced)


# ---- Pair frequencies and agreement ----

def pair_frequencies(preferences):
    """Relative frequency that i is preferred to j among the comparisons of i
    and j, over all assessors. Input: DataFrame with columns top_item,
    bottom_item (one row per assessor and comparison). Returns item_i, item_j,
    frequency (both orders of every pair); a pair that nobody compared has
    frequency 0."""
    counts = preferences.groupby(["top_item", "bottom_item"]).size()
    items = sorted(set(preferences["top_item"])
                   | set(preferences["bottom_item"]))
    rows = []
    for i in items:
        for j in items:
            if i != j:
                i_over_j = counts.get((i, j), 0)
                total = i_over_j + counts.get((j, i), 0)
                rows.append((i, j, i_over_j / total if total > 0 else 0.0))
    return pd.DataFrame(rows, columns=["item_i", "item_j", "frequency"])


def agreement(frequencies, mallows):
    """Correlation and mean absolute gap between pair frequencies (columns
    item_i, item_j, frequency) and Mallows probabilities (item_i, item_j,
    mallows_probability), over the pairs i < j present in both. Returns
    (correlation, mean_abs_gap, n_pairs_compared)."""
    merged = frequencies.merge(mallows, on=["item_i", "item_j"])
    merged = merged[merged["item_i"] < merged["item_j"]]
    a, b = merged["frequency"], merged["mallows_probability"]
    keep = a.notna() & b.notna()
    return a[keep].corr(b[keep]), (a[keep] - b[keep]).abs().mean(), keep.sum()
