//
//  ConnectedComponentsTests.swift
//  IOSAccessAssessmentTests
//

import Testing
@testable import PointNMapShared

@Suite("Connected Components")
struct ConnectedComponentsTests {
    @Test
    func connectedComponentsExpandsFromDequeuedNeighbor() throws {
        let connectedComponents = makeConnectedComponents(minimumComponentSize: 1)

        let result = try connectedComponents.fit(values: [0, 1, 2])

        #expect(normalized(result.clusters) == [[0, 1, 2]])
        #expect(result.outliers.isEmpty)
    }

    @Test
    func connectedComponentsSeparatesDisconnectedComponents() throws {
        let connectedComponents = makeConnectedComponents(minimumComponentSize: 1)

        let result = try connectedComponents.fit(values: [0, 1, 10, 11])

        #expect(normalized(result.clusters) == [[0, 1], [10, 11]])
        #expect(result.outliers.isEmpty)
    }

    @Test
    func connectedComponentsFiltersSmallComponentsAsOutliers() throws {
        let connectedComponents = makeConnectedComponents(minimumComponentSize: 2)

        let result = try connectedComponents.fit(values: [0, 10, 11])

        #expect(normalized(result.clusters) == [[10, 11]])
        #expect(result.outliers.sorted() == [0])
    }

    @Test
    func connectedComponentsHandlesEmptyAndSingletonInputs() throws {
        let connectedComponents = makeConnectedComponents(minimumComponentSize: 1)

        let emptyResult = try connectedComponents.fit(values: [])
        let singletonResult = try connectedComponents.fit(values: [7])

        #expect(emptyResult.clusters.isEmpty)
        #expect(emptyResult.outliers.isEmpty)
        #expect(singletonResult.clusters == [[7]])
        #expect(singletonResult.outliers.isEmpty)
    }

    @Test
    func connectedComponentsCallsAdjacencyFromCurrentNeighbor() throws {
        var comparedPairs: [(Int, Int)] = []
        let connectedComponents = ConnectedComponents<Int>(
            minimumComponentSize: 1,
            adjacencyFunction: { lhs, rhs, threshold in
                comparedPairs.append((lhs, rhs))
                return abs(lhs - rhs) <= Int(threshold)
            },
            adjacencyThreshold: 1
        )

        _ = try connectedComponents.fit(values: [0, 1, 2])

        #expect(comparedPairs.contains { $0 == (1, 2) })
    }

    private func makeConnectedComponents(
        minimumComponentSize: Int
    ) -> ConnectedComponents<Int> {
        ConnectedComponents(
            minimumComponentSize: minimumComponentSize,
            adjacencyFunction: { lhs, rhs, threshold in
                abs(lhs - rhs) <= Int(threshold)
            },
            adjacencyThreshold: 1
        )
    }

    private func normalized(_ clusters: [[Int]]) -> [[Int]] {
        clusters
            .map { $0.sorted() }
            .sorted { lhs, rhs in
                guard let lhsFirst = lhs.first, let rhsFirst = rhs.first else {
                    return lhs.count < rhs.count
                }
                return lhsFirst < rhsFirst
            }
    }
}
