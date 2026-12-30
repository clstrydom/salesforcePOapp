package com.clstrydom.poapp.data

import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable
import java.io.File
import java.nio.file.Files
import java.nio.file.StandardCopyOption.ATOMIC_MOVE
import java.nio.file.StandardCopyOption.REPLACE_EXISTING

/**
 * Small JSON file store in the app's private storage, one folder per signed-in
 * user (org id + user id), so a user switch never shows another user's cache
 * or sends their queued POs. Holds the offline cache and the outbox.
 */
class LocalStore(private val directory: File) {

    init { directory.mkdirs() }

    /** Replaces the file in one step, so a crash can't leave half of it behind. */
    @Synchronized
    fun <T> save(name: String, serializer: KSerializer<T>, value: T) {
        val temp = File(directory, "$name.tmp")
        temp.outputStream().use {
            it.write(PoJson.encodeToString(serializer, value).toByteArray())
            it.fd.sync()
        }
        Files.move(temp.toPath(), file(name).toPath(), ATOMIC_MOVE, REPLACE_EXISTING)
    }

    @Synchronized
    fun <T> load(name: String, serializer: KSerializer<T>): T? {
        val file = file(name)
        if (!file.exists()) return null
        return runCatching { PoJson.decodeFromString(serializer, file.readText()) }.getOrNull()
    }

    /** Removes downloaded data at sign-out. POs still waiting to sync are kept. */
    @Synchronized
    fun clearCache() {
        directory.listFiles()?.filter { it.name != file(OUTBOX).name }?.forEach { it.delete() }
    }

    private fun file(name: String) = File(directory, "$name.json")

    companion object { const val OUTBOX = "outbox" }
}

/** A cached value plus when it was last fetched from Salesforce (epoch millis). */
@Serializable
data class Cached<T>(val value: T, val fetchedAt: Long)
