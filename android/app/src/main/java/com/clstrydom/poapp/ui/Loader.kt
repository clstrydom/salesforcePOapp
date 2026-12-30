package com.clstrydom.poapp.ui

import com.clstrydom.poapp.data.Fetched
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update

data class LoadState<T>(
    val value: T? = null,
    val cachedAt: Long? = null,
    val loading: Boolean = false,
    val error: String? = null,
)

/** Loads one value for a screen, keeping the last one on show while it reloads or fails. */
class Loader<T> {
    private val _state = MutableStateFlow(LoadState<T>())
    val state: StateFlow<LoadState<T>> = _state.asStateFlow()

    suspend fun load(fetch: suspend () -> Fetched<T>) {
        _state.update { it.copy(loading = true) }
        try {
            val result = fetch()
            _state.value = LoadState(result.value, result.cachedAt)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            _state.update { it.copy(loading = false, error = e.displayMessage) }
        }
    }

    fun set(value: T) { _state.value = LoadState(value) }

    /** Drops the value, e.g. when a filter changes and it no longer applies. */
    fun clear() { _state.value = LoadState(loading = true) }

    fun fail(message: String?) = _state.update { it.copy(error = message) }
}

val Throwable.displayMessage: String get() = message?.ifBlank { null } ?: "Something went wrong."
