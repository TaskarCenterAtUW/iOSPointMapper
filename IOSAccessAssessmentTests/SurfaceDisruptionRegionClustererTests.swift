//
//  SurfaceDisruptionRegionClustererTests.swift
//  IOSAccessAssessmentTests
//

import Testing
import simd
@testable import PointNMapShared

@Suite("Surface Disruption Region Clusterer")
struct SurfaceDisruptionRegionClustererTests {
    private let clusterer = SurfaceDisruptionRegionClusterer()

    @Test
    func defaultThresholdIncludesOrthogonalAndDiagonalNeighbors() throws {
        let samples = [
            sample(index: 0, gridX: 0, gridY: 0, u: 0.00, v: 0.00),
            sample(index: 1, gridX: 1, gridY: 0, u: 0.09, v: 0.00),
            sample(index: 2, gridX: 1, gridY: 1, u: 0.09, v: 0.09)
        ]

        let result = try clusterer.cluster(
            samples: samples,
            predictionCellSize: 0.09,
            stride: 0.09,
            configuration: .init(minimumWindowCount: 1)
        )

        #expect(result.regions.count == 1)
        #expect(result.regions[0].windowIndices == [0, 1, 2])
    }

    @Test
    func centersBeyondThresholdRemainSeparate() throws {
        let samples = [
            sample(index: 0, gridX: 0, gridY: 0, u: 0.00, v: 0.00),
            sample(index: 1, gridX: 2, gridY: 0, u: 0.13, v: 0.00)
        ]

        let result = try clusterer.cluster(
            samples: samples,
            predictionCellSize: 0.09,
            stride: 0.09,
            configuration: .init(minimumWindowCount: 1)
        )

        #expect(result.regions.count == 2)
    }

    @Test
    func metricConnectionsAreTransitive() throws {
        let samples = [
            sample(index: 0, gridX: 0, gridY: 0, u: 0.00, v: 0.00),
            sample(index: 1, gridX: 1, gridY: 0, u: 0.10, v: 0.00),
            sample(index: 2, gridX: 2, gridY: 0, u: 0.20, v: 0.00)
        ]

        let result = try clusterer.cluster(
            samples: samples,
            predictionCellSize: 0.09,
            stride: 0.09,
            configuration: .init(adjacencyThresholdMeters: 0.11, minimumWindowCount: 1)
        )

        #expect(result.regions.count == 1)
        #expect(result.regions[0].windowIndices == [0, 1, 2])
    }

    @Test
    func noiseIsExcludedFromRegionsAndArea() throws {
        let samples = [
            sample(index: 0, gridX: 0, gridY: 0, u: 0.00, v: 0.00),
            sample(index: 1, gridX: 1, gridY: 0, u: 0.05, v: 0.00),
            sample(index: 2, gridX: 10, gridY: 0, u: 1.00, v: 0.00)
        ]

        let result = try clusterer.cluster(
            samples: samples,
            predictionCellSize: 0.10,
            stride: 0.05,
            configuration: .init(minimumWindowCount: 2)
        )

        #expect(result.regions.count == 1)
        #expect(result.regions[0].windowIndices == [0, 1])
        #expect(result.noiseWindowIndices == [2])
        #expect(abs(result.totalRegionAreaSquareMeters - 0.02) < 0.000_001)
    }

    @Test
    func regionAreaUsesPredictionCellSize() throws {
        let samples = [
            sample(index: 0, gridX: 0, gridY: 0, u: 0.00, v: 0.00),
            sample(index: 1, gridX: 1, gridY: 0, u: 0.09, v: 0.00),
            sample(index: 2, gridX: 2, gridY: 0, u: 0.18, v: 0.00)
        ]

        let result = try clusterer.cluster(
            samples: samples,
            predictionCellSize: 0.09,
            stride: 0.09,
            configuration: .init(adjacencyThresholdMeters: 0.10, minimumWindowCount: 1)
        )

        #expect(abs(result.regions[0].areaSquareMeters - 0.0243) < 0.000_001)
    }

    @Test
    func regionsHaveDeterministicOrderAndIDs() throws {
        let samples = [
            sample(index: 0, gridX: 0, gridY: 0, u: 0.00, v: 0.00),
            sample(index: 1, gridX: 1, gridY: 0, u: 0.09, v: 0.00),
            sample(index: 2, gridX: 10, gridY: 0, u: 0.90, v: 0.00),
            sample(index: 3, gridX: 11, gridY: 0, u: 0.99, v: 0.00)
        ]
        let configuration = SurfaceDisruptionClusteringConfiguration(minimumWindowCount: 2)

        let forward = try clusterer.cluster(
            samples: samples,
            predictionCellSize: 0.09,
            stride: 0.09,
            configuration: configuration
        )
        let reversed = try clusterer.cluster(
            samples: samples.reversed(),
            predictionCellSize: 0.09,
            stride: 0.09,
            configuration: configuration
        )

        #expect(forward == reversed)
        #expect(forward.regions.map(\.id) == ["0:0|1:0", "10:0|11:0"])
    }

    @Test
    func invalidConfigurationThrows() {
        expectError(.invalidAdjacencyThreshold) {
            _ = try clusterer.cluster(
                samples: [],
                predictionCellSize: 0.09,
                stride: 0.09,
                configuration: .init(adjacencyThresholdMeters: -.infinity)
            )
        }
        expectError(.invalidAdjacencyThreshold) {
            _ = try clusterer.cluster(
                samples: [],
                predictionCellSize: 0.09,
                stride: 0.09,
                configuration: .init(adjacencyThresholdMeters: -0.01)
            )
        }
        expectError(.invalidMinimumWindowCount) {
            _ = try clusterer.cluster(
                samples: [],
                predictionCellSize: 0.09,
                stride: 0.09,
                configuration: .init(minimumWindowCount: 0)
            )
        }
    }

    @Test
    func emptyAndAllIntactSamplesProduceNoRegions() throws {
        let emptyResult = try clusterer.cluster(
            samples: [],
            predictionCellSize: 0.09,
            stride: 0.09
        )
        let intactResult = try clusterer.cluster(
            samples: [
                sample(index: 0, gridX: 0, gridY: 0, u: 0.00, v: 0.00, isDisrupted: false)
            ],
            predictionCellSize: 0.09,
            stride: 0.09
        )

        #expect(emptyResult.regions.isEmpty)
        #expect(emptyResult.noiseWindowIndices.isEmpty)
        #expect(intactResult.regions.isEmpty)
        #expect(intactResult.noiseWindowIndices.isEmpty)
    }

    private func sample(
        index: Int,
        gridX: Int32,
        gridY: Int32,
        u: Float,
        v: Float,
        isDisrupted: Bool = true
    ) -> SurfaceDisruptionWindowSample {
        SurfaceDisruptionWindowSample(
            windowIndex: index,
            gridIndex: SIMD2(gridX, gridY),
            planeCenter: SIMD2(u, v),
            worldCenter: SIMD3(u, 0, v),
            hasSurfaceDisruption: isDisrupted
        )
    }

    private func expectError(
        _ expectedError: SurfaceDisruptionClusteringError,
        operation: () throws -> Void
    ) {
        do {
            try operation()
            Issue.record("Expected \(expectedError)")
        } catch let error as SurfaceDisruptionClusteringError {
            #expect(error == expectedError)
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }
}
