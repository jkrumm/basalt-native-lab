#if os(iOS)
    import Foundation

    /// The App Group the three iPhone arms share the photos through (docs/spikes/dataset.md: over 1536 MiB).
    public let datasetGroup = "group.com.jkrumm.basaltlab"

    /// `<group container>/Library/dataset`, what `make dataset-phone` fills (`devicectl` cannot write at the root). Nil without the entitlement, as in an unsigned
    /// simulator build.
    public func datasetURL(
        container: URL? = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: datasetGroup)
    ) -> URL? {
        container?.appending(path: "Library/dataset", directoryHint: .isDirectory)
    }

    extension LabPaths {
        /// The iPhone's paths: the arm's data in Application Support (the sandbox home is not writable), the images in the
        /// shared group. `BASALT_LAB_HOME` and `LAB_DATASET_DIR` still override, which a simulator run uses.
        public static func phone(
            arm: String, environment: [String: String] = ProcessInfo.processInfo.environment,
            dataset: URL? = datasetURL()
        ) -> LabPaths {
            var environment = environment
            if environment["BASALT_LAB_HOME"] == nil {
                environment["BASALT_LAB_HOME"] = URL.applicationSupportDirectory.appending(path: "BasaltLab").path
            }
            if environment["LAB_DATASET_DIR"] == nil, let dataset {
                environment["LAB_DATASET_DIR"] = dataset.appending(path: "images").path
            }
            return LabPaths(arm: arm, environment: environment)
        }
    }
#endif
