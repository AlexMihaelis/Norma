FROM mcr.microsoft.com/dotnet/sdk:9.0 AS build
WORKDIR /src

# Сначала только файлы проектов: слои с восстановлением пакетов кэшируются,
# пока не менялся csproj.
COPY global.json Directory.Build.props ./
COPY src/Norma.Core/Norma.Core.csproj src/Norma.Core/
COPY src/Norma.Api/Norma.Api.csproj src/Norma.Api/
RUN dotnet restore src/Norma.Api/Norma.Api.csproj

COPY src/Norma.Core/ src/Norma.Core/
COPY src/Norma.Api/ src/Norma.Api/
RUN dotnet publish src/Norma.Api/Norma.Api.csproj -c Release -o /out --no-restore

FROM mcr.microsoft.com/dotnet/aspnet:9.0 AS runtime
WORKDIR /app
COPY --from=build /out .
ENV ASPNETCORE_URLS=http://+:8080
EXPOSE 8080
ENTRYPOINT ["dotnet", "Norma.Api.dll"]
