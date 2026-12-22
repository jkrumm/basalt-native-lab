/** SPEC P6: author, licence and source link of one photo. */
import { useQuery } from '@tanstack/react-query'
import { Facts } from 'basalt-ui/page'
import { Button } from 'basalt-ui/ui/button'
import { ExternalLink } from 'lucide-react'
import { invoke } from '../../lab/native'
import { react } from '../../lab/port'
import { photoInfoQuery } from '../../queries/photos'

/** `https://creativecommons.org/licenses/by/2.0/` as `CC BY 2.0`; anything else as it is. */
export function licenceName(url: string): string {
  const match = /creativecommons\.org\/licenses\/([a-z-]+)\/([0-9.]+)/.exec(url)
  return match ? `CC ${match[1]!.toUpperCase()} ${match[2]}` : url
}

export function PhotoFacts({ id }: { id: string | undefined }) {
  const { data } = useQuery(photoInfoQuery(id))
  if (id === undefined) return <p className="text-sm text-muted-foreground">Select a photo</p>
  if (!data) return null
  return (
    <div className="flex flex-col gap-3">
      <Facts
        rows={[
          { label: 'Title', value: data.title },
          { label: 'Author', value: data.author },
          { label: 'Licence', value: licenceName(data.licence) },
        ]}
      />
      <div>
        <Button variant="ghost" onClick={() => react(() => void invoke('photo_open_source', { id }))}>
          <ExternalLink />
          Source
        </Button>
      </div>
    </div>
  )
}
