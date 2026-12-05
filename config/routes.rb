#The MIT License (MIT)
#
#Copyright (c) 2026 rick barrette
#
#Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
#
#The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
#
#THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

RedmineApp::Application.routes.draw do
  get 'bookmarks', to: 'linkding_bookmarks#index', as: :linkding_bookmarks
  post 'bookmarks', to: 'linkding_bookmarks#create'
  get 'bookmarks/new', to: 'linkding_bookmarks#new', as: :new_linkding_bookmark
  get 'bookmarks/check', to: 'linkding_bookmarks#check', as: :check_linkding_bookmarks
  # A bookmark's buttons (archive, remove, mark as read...) and bulk edit
  post 'bookmarks/action', to: 'linkding_bookmarks#act', as: :linkding_bookmarks_action
  get 'bookmarks/:id', to: 'linkding_bookmarks#show', as: :linkding_bookmark, constraints: { id: /\d+/ }
  patch 'bookmarks/:id', to: 'linkding_bookmarks#update', constraints: { id: /\d+/ }
  get 'bookmarks/:id/edit', to: 'linkding_bookmarks#edit', as: :edit_linkding_bookmark, constraints: { id: /\d+/ }
  get 'bookmarks/:id/assets/:asset_id', to: 'linkding_bookmarks#asset', as: :linkding_bookmark_asset,
                                        constraints: { id: /\d+/, asset_id: /\d+/ }
end
