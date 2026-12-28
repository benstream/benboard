package org.futo.inputmethod.latin.uix

fun swiftKeyImportProgressState(
    current: SwiftKeyImportState,
    progress: SwiftKeyImportState.Importing
): SwiftKeyImportState = if (current is SwiftKeyImportState.Importing) progress else current
