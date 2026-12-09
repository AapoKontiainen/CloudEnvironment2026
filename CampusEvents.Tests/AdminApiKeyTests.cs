using System.Net;
using System.Net.Http.Json;
using CampusEvents.Models;
using Microsoft.AspNetCore.Mvc.Testing;

namespace CampusEvents.Tests;

public class AdminApiKeyTests : IClassFixture<TestAppFactory>
{
    private readonly HttpClient _client;

    public AdminApiKeyTests(TestAppFactory factory)
    {
        _client = factory.CreateClient(new WebApplicationFactoryClientOptions
        {
            BaseAddress = new Uri("https://localhost")
        });
    }

    [Fact]
    public async Task CreateEvent_WithoutApiKey_ReturnsUnauthorized()
    {
        HttpResponseMessage response =
            await _client.PostAsJsonAsync("/api/events", CreateEvent());

        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
    }

    [Fact]
    public async Task CreateEvent_WithWrongApiKey_ReturnsUnauthorized()
    {
        using var request = new HttpRequestMessage(HttpMethod.Post, "/api/events")
        {
            Content = JsonContent.Create(CreateEvent())
        };
        request.Headers.Add("X-Api-Key", "wrong-key");

        HttpResponseMessage response = await _client.SendAsync(request);

        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
    }

    [Fact]
    public async Task CreateEvent_WithApiKey_ReturnsCreated()
    {
        using var request = new HttpRequestMessage(HttpMethod.Post, "/api/events")
        {
            Content = JsonContent.Create(CreateEvent())
        };
        request.Headers.Add("X-Api-Key", "test-key");

        HttpResponseMessage response = await _client.SendAsync(request);

        Assert.Equal(HttpStatusCode.Created, response.StatusCode);
    }

    private static CreateEventRequest CreateEvent() =>
        new(
            "Protected event",
            "Created by the API key integration test.",
            "Test room",
            DateTime.UtcNow.AddDays(1),
            5);
}
