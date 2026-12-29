// Prism's grammar files register on a global `Prism`, which its core sets only where `global` exists: not here.
import Prism from 'prismjs'

Object.assign(globalThis, { Prism })

export default Prism
