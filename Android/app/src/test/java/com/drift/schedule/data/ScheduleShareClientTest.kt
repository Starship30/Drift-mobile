package com.drift.schedule.data

import org.junit.Assert.*
import org.junit.Test
import org.json.JSONException
import java.io.IOException
import java.net.SocketTimeoutException
import java.net.UnknownHostException
import java.util.concurrent.CancellationException
import javax.net.ssl.SSLException

class ScheduleShareClientTest {
    @Test fun normalizesDefaultAndRepeatedEndpointSuffixes() {
        val expected = "https://starbase401.top/api/drift"
        for (input in listOf("", "  ", expected, "$expected///", "$expected/sync///", "$expected/sync///sync///")) {
            assertEquals(expected, ScheduleShareClient.resolveBaseUrl(input))
        }
        assertEquals("https://custom.example/api", ScheduleShareClient.resolveBaseUrl(" https://custom.example/api/sync/// "))
    }

    @Test fun preservesServerErrorsInsteadOfCallingThemNetworkFailures() {
        for (status in listOf(400, 403, 404, 500)) {
            val error = ScheduleShareClient.serverError(status, "{\"error\":\"服务端具体原因\"}")
            assertEquals("服务端具体原因", ScheduleShareClient.failureMessage(error))
        }
        assertEquals("请求失败（HTTP 502）", ScheduleShareClient.serverError(502, "<html>gateway</html>").message)
    }

    @Test fun separatesJsonAndTransportErrors() {
        assertEquals("服务器响应格式异常", ScheduleShareClient.failureMessage(JSONException("bad json")))
        assertTrue(ScheduleShareClient.failureMessage(SocketTimeoutException()).contains("连接超时"))
        assertTrue(ScheduleShareClient.failureMessage(UnknownHostException()).contains("域名解析失败"))
        assertTrue(ScheduleShareClient.failureMessage(SSLException("bad cert")).contains("TLS"))
        assertTrue(ScheduleShareClient.failureMessage(IOException()).contains("网络连接失败"))
    }

    @Test fun propagatesCoroutineCancellation() {
        assertThrows(CancellationException::class.java) { ScheduleShareClient.failureMessage(CancellationException()) }
    }

    @Test fun rejectsSuccessfulHtmlAndWrongJsonSchemas() {
        val raw = "{ \"courses\": [], \"name\":\"原样保留\" }"
        assertEquals(raw, ScheduleShareClient.validateSchedule(raw))
        for (bad in listOf("<html>SPA</html>", "{}", "[]", "{\"courses\":{}}")) {
            assertThrows(JSONException::class.java) { ScheduleShareClient.validateSchedule(bad) }
        }
    }

    @Test fun offlineFallbackRetainsPrivacyFilteringAndCodeFormats() {
        val raw = "{\"courses\":[],\"scheduleOverrides\":[1],\"overrides\":[2]}"
        val restored = ScheduleShareClient.decodeLocalToken(ScheduleShareClient.encodeLocalToken(raw)).getOrThrow()
        assertFalse(restored.contains("scheduleOverrides"))
        assertFalse(restored.contains("overrides"))
        assertTrue(ScheduleShareClient.isSyncId(ScheduleShareClient.generateSyncId()))
        assertTrue(ScheduleShareClient.isShortCode("ABCD23"))
        assertFalse(ScheduleShareClient.isSyncId("ABCD234I"))
    }
}
