# Where the clusters live

Matter 1.6.1 has over 150 clusters. `Matter` has those that the protocol itself or the library's own devices use, and the `MatterClusters` product has the others. An app that wants them adds the product and writes `import MatterClusters`.

## Why two products

Measured on 2027-01-02, on an Apple M5 Pro with Swift 6.4, with `Interop/Sources/interop-device`: a small device with three lights and a sensor. 139 more clusters were generated and added in each of the two ways. Each time of "our code" is the middle one of three builds.

| | Today | Product, imported | All in `Matter` |
|---|---|---|---|
| Release, clean build | 33.8 s | 48.6 s | 53.2 s |
| Release, our code only | 11.8 s | 26.8 s | 30.3 s |
| Debug, clean build | 19.9 s | 25.4 s | 23.8 s |
| Debug, our code only | 2.1 s | 6.3 s | 5.9 s |
| Program, stripped | 6.8 MB | 11.1 MB | 11.1 MB |

- **The cost is real, and many apps don't need to pay it.** A door sensor would be 4.4 MB larger, for televisions and cameras. With a product, it builds and weighs what it does today.
- **The linker doesn't help.** A program gets every cluster of a module that it links, used or not, so leaving them in `Matter` can't be made free.
- **Names.** In `Matter`, the cluster `Channel` made `Channel` ambiguous in a file that also imports SwiftNIO. It did so in our own `MatterNIO`, and would in the apps of others.

## What follows

- A cluster that is in `Matter` stays there: moving it would break who uses it.
- An app that imports `MatterClusters` pays for all of it. If that is too much for someone, it can be split by domain later.
- The `module` of a cluster's notes, in `Tools/Sources/ClusterGenerator`, says where it goes.
