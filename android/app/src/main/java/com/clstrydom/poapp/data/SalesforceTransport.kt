package com.clstrydom.poapp.data

import com.salesforce.androidsdk.rest.RestClient
import com.salesforce.androidsdk.rest.RestRequest
import com.salesforce.androidsdk.rest.RestRequest.RestMethod
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.RequestBody.Companion.toRequestBody
import java.io.IOException

/**
 * Sends requests as one signed-in user through the Mobile SDK's [RestClient],
 * which adds the access token and refreshes it when it has expired.
 */
class SalesforceTransport(private val client: RestClient) : Transport {

    override suspend fun send(method: String, path: String, body: String?): HttpAnswer = withContext(Dispatchers.IO) {
        val request = if (body == null) {
            RestRequest(RestMethod.valueOf(method), path)
        } else {
            RestRequest(RestMethod.valueOf(method), path, body.toRequestBody(JSON))
        }
        try {
            val response = client.sendSync(request)
            HttpAnswer(response.statusCode, response.asString())
        } catch (e: RestClient.RefreshTokenRevokedException) {
            throw SessionEndedException()
        } catch (e: IOException) {
            // No HTTP answer: no network, DNS or TLS failure, timeout, dropped connection.
            throw OfflineException(cause = e)
        }
    }

    private companion object {
        val JSON = "application/json; charset=utf-8".toMediaType()
    }
}
