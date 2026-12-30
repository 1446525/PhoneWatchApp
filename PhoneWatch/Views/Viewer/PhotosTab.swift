//
//  PhotosTab.swift
//  PhoneWatch
//

import SwiftUI
import UIKit

struct PhotosTab: View {
    @EnvironmentObject private var app: AppModel
    @State private var selectedPhoto: RemotePhoto?

    private let columns = [
        GridItem(.flexible(), spacing: 6),
        GridItem(.flexible(), spacing: 6),
        GridItem(.flexible(), spacing: 6)
    ]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                header

                if let error = app.viewerPhotosError, !app.viewerPhotos.isEmpty {
                    Text(error)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Color(hex: 0xFFE1B5))
                        .padding(11)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.pwAmber.opacity(0.1))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(Color.pwAmber.opacity(0.25), lineWidth: 1)
                        )
                }

                if app.viewerPhotosLoading && app.viewerPhotos.isEmpty {
                    VStack(spacing: 12) {
                        ProgressView().tint(Color.pwMint)
                        Text("Loading camera roll previews…")
                            .font(.system(size: 14))
                            .foregroundStyle(Color.pwSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 60)
                    .pwCard()
                } else if app.viewerPhotos.isEmpty {
                    emptyState.pwCard()
                } else {
                    LazyVGrid(columns: columns, spacing: 6) {
                        ForEach(app.viewerPhotos) { photo in
                            Button {
                                selectedPhoto = photo
                            } label: {
                                PhotoThumbnailView(photo: photo)
                            }
                            .buttonStyle(PWPressButtonStyle())
                        }
                    }
                }

                Text("Previews of the 12 most recent photos on the monitored phone, refreshed when it syncs. Only people with the pairing code can see them.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color.pwTertiary)
                    .lineSpacing(2)
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 30)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
        .refreshable {
            if !app.isDemo {
                await app.loadViewerPhotos(force: true)
            }
        }
        .task(id: app.viewerCode) {
            if !app.isDemo {
                await app.loadViewerPhotos()
            }
        }
        .fullScreenCover(item: $selectedPhoto) { photo in
            PhotoDetailView(photo: photo)
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("CAMERA ROLL PREVIEWS")
                    .font(.system(size: 11, weight: .bold))
                    .tracking(1.2)
                    .foregroundStyle(Color.pwSecondary)
                Text("Recent photos")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Color.pwText)
            }
            Spacer(minLength: 8)
            if !app.viewerPhotos.isEmpty {
                PWInfoChip(text: "\(app.viewerPhotos.count) photos", tint: .pwMint)
            }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if let error = app.viewerPhotosError {
            VStack(spacing: 12) {
                PWEmptyState(
                    icon: "photo.on.rectangle.angled",
                    title: "Couldn't load photos",
                    message: error
                )
                Button {
                    Task { await app.loadViewerPhotos(force: true) }
                } label: {
                    if app.viewerPhotosLoading {
                        HStack(spacing: 8) {
                            ProgressView().tint(Color.pwMintInk)
                            Text("Trying again…")
                        }
                    } else {
                        Text("Try again")
                    }
                }
                .buttonStyle(PWPrimaryButtonStyle())
                .disabled(app.viewerPhotosLoading)
                .padding(.horizontal, 8)
                .padding(.bottom, 8)
            }
        } else if app.isDemo {
            PWEmptyState(
                icon: "photo.on.rectangle.angled",
                title: "No demo photos",
                message: "Pair a phone to see its camera roll previews here. The monitored phone shares its 12 most recent photos as thumbnails."
            )
        } else {
            PWEmptyState(
                icon: "photo.on.rectangle.angled",
                title: "No photos shared yet",
                message: "On the monitored phone, open the browser menu, enter the admin code, and allow Photos. Thumbnails appear here after the next sync."
            )
        }
    }
}

// MARK: - Thumbnail

struct PhotoThumbnailView: View {
    let photo: RemotePhoto
    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        ZStack {
            Color.pwCardRaised
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else if failed {
                Image(systemName: "photo")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Color.pwSecondary)
            } else {
                ProgressView()
                    .controlSize(.small)
                    .tint(Color.pwSecondary)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.pwStroke, lineWidth: 1)
        )
        .task(id: photo.id) {
            let loaded = PhotoDecoder.image(from: photo.dataUrl)
            image = loaded
            failed = loaded == nil
        }
    }
}

// MARK: - Full-screen viewer

struct PhotoDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let photo: RemotePhoto

    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ProgressView()
                    .controlSize(.large)
                    .tint(.white)
            }

            VStack {
                HStack {
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 38, height: 38)
                            .background(
                                Circle().fill(Color.white.opacity(0.16))
                            )
                    }
                    .accessibilityLabel("Close photo")
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)

                Spacer()

                VStack(alignment: .leading, spacing: 4) {
                    Text(PWFormatter.dateTime(photo.createdAt))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                    HStack(spacing: 8) {
                        if let width = photo.width, let height = photo.height {
                            Text("\(width) × \(height)")
                        }
                        if photo.latitude != nil, photo.longitude != nil {
                            Text("· Includes location")
                        }
                    }
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color.white.opacity(0.68))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
                .background(Color.black.opacity(0.45))
            }
        }
        .preferredColorScheme(.dark)
        .task(id: photo.id) {
            image = PhotoDecoder.image(from: photo.dataUrl)
        }
    }
}

enum PhotoDecoder {
    static func image(from dataUrl: String) -> UIImage? {
        guard let comma = dataUrl.firstIndex(of: ",") else { return nil }
        let base64 = String(dataUrl[dataUrl.index(after: comma)...])
        guard let data = Data(base64Encoded: base64, options: .ignoreUnknownCharacters) else { return nil }
        return UIImage(data: data)
    }
}
