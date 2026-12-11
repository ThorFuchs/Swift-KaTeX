# ``KaTeXRenderer``

## Topics

### Creating a renderer

- ``shared``
- ``init(store:engine:)``

### Managing the renderer's lifecycle

- ``prewarm()``
- ``reset()``

### Rendering artwork

- ``render(_:displayMode:fontSize:color:options:)``
- ``render(batch:)``
- ``Request``
- ``cached(_:displayMode:fontSize:color:options:)``
- ``referenceFontSize``

### Sharing artwork

- ``store``
- ``artworkKey(_:displayMode:color:options:)``

### Rendering strings

- ``mathML(_:displayMode:options:)``
- ``renderHTML(_:displayMode:options:)``
- ``engine``

### Inspecting the bundled engine

- ``katexVersion``
- ``engineVersion``
- ``maximumSourceLength``
